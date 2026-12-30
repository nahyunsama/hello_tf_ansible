# M02 · 웹 서버 동시 구성

**목표** — 한 번의 플레이북 실행으로 두 대에 Nginx를 설치한다. 응답 본문만 보고도 어떤 서버가 어떤 버전을 제공하는지 구별한다. [M00](../00_Terraform/guideline.md)의 `02_MultiVM/lab/`에서 작업한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/02_MultiVM/00_Terraform/lab"
```

## 1. 기존 역할 재사용

1. [A04](../../01_Ansible/04_Roles/guideline.md)에서 작성한 `roles/web/`과 `site.yml`을 이 실습 폴더로 복사한다. 이전 인벤토리와 Vault 파일은 가져오지 않는다.
2. `site.yml`의 첫 play는 `hosts: web`, `become: true`로 둔다. 웹 서버에만 `web` 역할을 실행한다. 이번 단계에서는 `serial`을 지정하지 않는다.
3. `group_vars/web.yml`에 `web_message: v1`, `web_environment: multivm`을 정의한다. `roles/web/templates/index.html.j2`의 본문은 `{{ inventory_hostname }} {{ web_message }}` 한 줄로 한다.
4. 각 호스트의 `post_tasks`에서 `ansible.builtin.uri`로 `http://127.0.0.1/`을 조회한다. HTTP 200과 해당 호스트의 별칭 및 버전이 맞는지 `assert`로 확인한다.

A04 역할을 복사하고 site.yml은 아래 전체 예제로 작성한다.

```bash
mkdir -p roles group_vars host_vars
cp -r "$ROOT/01_Ansible/01_Inventory_and_SSH/lab/roles/web" roles/
ls roles/web/templates
```

`group_vars/web.yml`

```bash
cat > group_vars/web.yml <<'EOF'
web_message: v1
web_environment: multivm
EOF
```

`site.yml`

```bash
cat > site.yml <<'EOF'
- name: 웹 서버 구성
  hosts: web
  become: true
  roles: [web]
  post_tasks:
    - name: 실제 배포 결과 확인
      when: not ansible_check_mode
      block:
        - name: 게스트의 HTTP 응답 읽기
          ansible.builtin.uri:
            url: http://127.0.0.1/
            status_code: 200
            return_content: true
          register: page
        - name: 본문 비교
          ansible.builtin.assert:
            that: page.content | trim == (inventory_hostname ~ ' ' ~ web_message)
EOF
```

각 VM에서 자기 주소로 요청하므로 web02가 web01의 본문을 반환하면 web02의 검증이 실패한다.

## 2. 두 대에 배포하고 비교하기

```bash
ansible web --list-hosts
ansible-playbook site.yml --syntax-check
ansible-playbook site.yml --limit web
ansible-playbook site.yml --limit web
```

첫 실행에서는 각 작업 아래에 두 호스트의 결과가 보인다. 즉시 재실행했을 때 양쪽 모두 `changed=0`인지 본다. 패키지 설치 중 노트북이 느려지면 `ansible-playbook site.yml --limit web -f 1`로 동시 작업 수를 줄인다.

Fedora에서 IP 맵을 조회해 브라우저나 curl로 두 서버에 직접 요청한다. 아래의 셸 변수는 이후 세션에서도 사용한다. 새 셸을 열거나 VM 주소가 바뀌면 다시 입력한다.

```bash
terraform output ips
read -rp 'web01 IPv4 > ' WEB1
read -rp 'web02 IPv4 > ' WEB2
curl -fsS "http://$WEB1/"
curl -fsS "http://$WEB2/"
```

## 3. 그룹 값과 개별 값 비교

`host_vars/web02.yml`에만 `web_message: preview`를 추가한다. `ansible-playbook site.yml --limit web02`를 실행하고 두 주소를 다시 조회한다. 실험이 끝나면 해당 변수 정의를 제거하고 `web` 그룹 전체에 다시 적용한다.

web02.yml이 없는 첫 실습 기준이다. 마지막에는 빈 변수 맵을 저장한다.

```bash
echo 'web_message: preview' > host_vars/web02.yml
ansible-playbook site.yml --limit web02
curl -fsS "http://$WEB1/"
curl -fsS "http://$WEB2/"
echo '{}' > host_vars/web02.yml
ansible-playbook site.yml --limit web
curl -fsS "http://$WEB2/"
```

## 완료 기준

- [ ] 첫 요청은 `web01 v1`, 두 번째 요청은 `web02 v1`을 반환한다.
- [ ] 개별 값을 지정한 동안에는 web02만 `preview`를 반환했다. 다음 실습 전 양쪽 모두 `v1`로 복구했다.
- [ ] `--limit web02`와 `-f 1` 중 어떤 옵션이 대상을 줄이고 어떤 옵션이 동시 실행 수를 줄이는지 설명할 수 있다.

---

[← M01 · 인벤토리 자동 생성](../01_Inventory/guideline.md) · [전체 로드맵](../../README.md) · [M03 · Nginx 로드밸런싱 →](../03_Load_Balancing/guideline.md)
