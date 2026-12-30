# A02 · 플레이북으로 Nginx 설치하기

**목표** — 패키지, 서비스, 파일을 각각 적절한 모듈로 관리한다. [A01](../01_Inventory_and_SSH/guideline.md)의 `lab/`에서 작업한다. 대상은 `web` 그룹의 Ubuntu VM 한 대다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
VM_IP=$(awk '/^web01 / {split($2,a,"="); print a[2]}' inventory.ini)
echo "$VM_IP"
```

## 직접 작성할 파일

`site.yml`에 play 하나를 만든다. `hosts: web`과 `become: true`를 지정한다. 기본 facts 수집은 유지한다. 아래 순서로 각 task에 목적이 보이는 이름을 붙인다.

| 작업 | 사용할 모듈과 조건 |
| --- | --- |
| 대상 확인 | `ansible.builtin.assert`로 `ansible_facts['distribution'] == 'Ubuntu'` 확인 |
| 웹 서버 설치 | `ansible.builtin.apt`로 `nginx`를 `present`로 유지한다. `update_cache: true`와 `cache_valid_time: 3600`을 사용한다. |
| 페이지 쓰기 | `ansible.builtin.copy`로 `/var/www/html/index.html`에 `lab-web01 ready`를 적는다. 소유자와 그룹은 root, 모드는 `"0644"`로 지정한다. |
| 서비스 유지 | `ansible.builtin.service`에서 `nginx`를 `started`, `enabled: true`로 둔다. |
| HTTP 확인 | `ansible.builtin.uri`로 게스트의 `http://127.0.0.1/`을 조회한다. 상태 코드 200과 `return_content: true`를 지정하고 결과를 `page`에 등록한다. |
| 본문 확인 | `ansible.builtin.assert`로 `'lab-web01 ready' in page.content`를 확인한다. |

모듈 인자는 `ansible-doc ansible.builtin.apt`처럼 찾아본다. 첫 설치 때 패키지 잠금이 걸리면 `cloud-init status --wait`와 패키지 업데이트 진행 상태를 확인하고 끝난 뒤 다시 시도한다.

`site.yml`

```bash
cat > site.yml <<'EOF'
- name: 웹 서버 구성
  hosts: web
  become: true
  tasks:
    - name: Ubuntu 확인
      ansible.builtin.assert:
        that: ansible_facts['distribution'] == 'Ubuntu'
    - name: Nginx 설치
      ansible.builtin.apt:
        name: nginx
        state: present
        update_cache: true
        cache_valid_time: 3600
    - name: 시작 페이지 쓰기
      ansible.builtin.copy:
        content: "lab-web01 ready\n"
        dest: /var/www/html/index.html
        owner: root
        group: root
        mode: "0644"
    - name: 부팅 시 자동 시작 및 실행 유지
      ansible.builtin.service:
        name: nginx
        state: started
        enabled: true
    - name: 게스트의 HTTP 응답 읽기
      ansible.builtin.uri:
        url: http://127.0.0.1/
        status_code: 200
        return_content: true
      register: page
    - name: 본문 비교
      ansible.builtin.assert:
        that: page.content | trim == 'lab-web01 ready'
EOF
```

## 적용과 재실행

```bash
ansible-playbook -i inventory.ini site.yml --list-hosts
ansible-playbook -i inventory.ini site.yml --syntax-check
ansible-playbook -i inventory.ini site.yml --limit web01
ansible-playbook -i inventory.ini site.yml --limit web01
```

호스트에서도 `curl -fsS "http://$VM_IP/"`로 본문을 확인한다. 셸에 주소가 없으면 A01에서처럼 다시 설정한다. 게스트 내부에서는 성공하는데 호스트에서 실패하면 주소와 서비스 수신 포트, 방화벽 경로를 확인한다.

수동 변경 전후와 복구된 본문을 비교한다. 마지막 본문은 lab-web01 ready다.

```bash
curl -fsS "http://$VM_IP/"
ansible -i inventory.ini web01 -b -m ansible.builtin.copy -a 'dest=/var/www/html/index.html content=manual mode=0644'
curl -fsS "http://$VM_IP/"
ansible-playbook -i inventory.ini site.yml --limit web01
curl -fsS "http://$VM_IP/"
```

## 완료 기준

- [ ] 첫 실행에서 필요한 작업만 변경되고 바로 이어 실행했을 때 `failed=0`, `unreachable=0`, `changed=0`이다.
- [ ] VM의 웹 페이지를 수동으로 바꾸고 재실행하면 copy 작업이 원래 본문을 복구한다.
- [ ] 고정 문자열을 템플릿으로 바꿀 수 있게 `site.yml`과 VM을 유지한다.

첫 설치를 미리 보는 check 모드에서는 패키지가 실제로 설치되지 않아 후속 서비스 확인이 실패할 수 있다. [check 모드의 한계](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_checkmode.html)를 확인한다.

---

[← A01 · 인벤토리와 SSH](../01_Inventory_and_SSH/guideline.md) · [전체 로드맵](../../README.md) · [A03 · 템플릿과 핸들러 →](../03_Templates_and_Handlers/guideline.md)
