# M04 · 한 대씩 순차 배포하기

**목표** — 두 웹 서버에 새 버전을 한 대씩 배포한다. 첫 서버에서 검증이 실패하면 다음 서버가 그대로 남아야 한다. [M00](../00_Terraform/guideline.md)의 `02_MultiVM/lab/`에서 터미널 두 개를 사용한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. 파일명 아래의 코드 전문을 편집기에 붙여 넣고 저장한다. Bash 블록은 터미널에서 실행한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/02_MultiVM/00_Terraform/lab"
```

## 1. 배포 중 응답 관찰

첫 터미널에 [M03](../03_Load_Balancing/guideline.md)의 `LB` 값이 있는지 확인한다. 아래 명령으로 요청을 계속 보내다가 관찰이 끝나면 Ctrl+C로 멈춘다.

```bash
while true; do
  printf '%s ' "$(date +%T)"
  curl -fsS --max-time 4 "http://${LB:?LB 변수를 설정한다}:8080/" || printf 'REQUEST_FAILED'
  printf '\n'
  sleep 1
done
```

## 2. 실패하면 배포 멈추기

두 번째 터미널에서 아래 전체 예제를 저장한다. 웹 서버 play에만 `serial: 1`, `order: sorted`, `any_errors_fatal: true`를 설정한다.

- [serial](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_strategies.html)을 사용하면 현재 묶음의 역할, 핸들러와 사후 검증이 끝나야 다음 묶음으로 넘어간다. 이 실습은 한 묶음에 한 대다.
- `post_tasks`의 HTTP 검사가 실제 응답 본문과 배포하려는 값을 비교하는지 확인한다. 실패를 무시하는 옵션은 사용하지 않는다.
- `group_vars/web.yml`의 `web_message`를 `v2`로 바꾼다. 먼저 검증 실패를 연습하기 위해 web01의 사후 검사에만 일시적으로 틀린 기대값을 넣는다. 예를 들어 `when: inventory_hostname == 'web01'` 조건으로 항상 실패하는 `ansible.builtin.fail` 작업을 검증 끝에 추가한다.

`group_vars/web.yml`

```yaml
web_message: v2
web_environment: multivm
```

```bash
cat group_vars/web.yml
```

### 실패 실험용 전체 플레이북

아래 예제에서 정상 배포로 전환할 때는 `web01에서 중단 연습` 작업만 제거한다. 실패하더라도 web01에 이미 배포한 v2는 그대로 남는다.

`site.yml`

```yaml
- name: 웹 서버 구성
  hosts: web
  become: true
  serial: 1
  order: sorted
  any_errors_fatal: true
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
    - name: web01에서 중단 연습
      ansible.builtin.fail:
        msg: 다음 서버 배포 중단 확인
      when: inventory_hostname == 'web01' and not ansible_check_mode

- name: 프록시 구성
  hosts: loadbalancer
  become: true
  roles: [loadbalancer]
```

```bash
ansible-playbook site.yml --limit web --list-hosts
ansible-playbook site.yml --limit web --syntax-check
ansible-playbook site.yml --limit web
```

이번 실행은 의도적으로 실패한다. [M02](../02_Web_Cluster/guideline.md)처럼 두 서버의 80번에 직접 요청한다. web01은 이미 v2로 바뀌었고 web02는 v1이어야 한다. **배포 중단만으로 web01이 자동 복구되지는 않는다.** 첫 터미널에서 두 버전이 섞이는 구간을 관찰한다.

## 3. 정상 배포와 되돌리기

1. 임시 실패 작업을 삭제하고 `ansible-playbook site.yml --limit web`을 다시 실행한다. web01 검증 후 web02가 v2로 바뀌는지 확인한다.
2. `web_message`를 `v1`으로 되돌려 같은 명령으로 이전 버전을 복원한다. 이어 `v2`로 다시 배포한다.
3. 관찰을 끝내고 첫 터미널에서 `sample_multivm_responses | sort | uniq -c`를 실행한다. 두 서버의 v2 응답이 보여야 한다.

두 번째 터미널에서 실행한다. 각 실행 후 첫 터미널의 버전을 확인한다.

`site.yml`

```yaml
- name: 웹 서버 구성
  hosts: web
  become: true
  serial: 1
  order: sorted
  any_errors_fatal: true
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

- name: 프록시 구성
  hosts: loadbalancer
  become: true
  roles: [loadbalancer]
```

```bash
ansible-playbook site.yml --syntax-check
ansible-playbook site.yml --limit web
```

`group_vars/web.yml`

```yaml
web_message: v1
web_environment: multivm
```

```bash
ansible-playbook site.yml --limit web
```

`group_vars/web.yml`

```yaml
web_message: v2
web_environment: multivm
```

```bash
ansible-playbook site.yml --limit web
ansible-playbook site.yml
```

## 완료 기준

- [ ] 의도적 실패 시 web02는 v1을 유지했다. 실패 작업은 제거했다.
- [ ] 마지막 `ansible-playbook site.yml`에서 모든 노드가 성공하고 변경은 없다.
- [ ] `serial: 1`은 작업 순서를 제어한다. 프록시에서 해당 서버로 가는 트래픽을 차단하지 않으므로 이번 정적 페이지 배포 결과만으로 무중단을 보장할 수 없는 이유를 설명할 수 있다.

---

[← M03 · Nginx 로드밸런싱](../03_Load_Balancing/guideline.md) · [전체 로드맵](../../README.md) · [M05 · 장애 복구와 재구축 →](../05_Recovery/guideline.md)
