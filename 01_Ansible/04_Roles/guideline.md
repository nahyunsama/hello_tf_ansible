# A04 · 웹 서버 구성을 역할로 분리하기

**목표** — 팀원이 다른 호스트 그룹에도 같은 웹 서버 구성을 적용할 수 있게 정리한다. [A01의 작업 폴더](../01_Inventory_and_SSH/guideline.md)에서 A03까지 동작하던 파일을 옮긴다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
VM_IP=$(awk '/^web01 / {split($2,a,"="); print a[2]}' inventory.ini)
echo "$VM_IP"
```

## 분리 전 기준선

`ansible-playbook -i inventory.ini site.yml`의 결과와 `curl -fsSi "http://$VM_IP/"`의 본문 및 실습 헤더를 기록한다. 같은 작업이 두 곳에서 실행되지 않도록 옮긴 작업은 원본에서 뺀다.

## 직접 만들 구조

```text
lab/
├── inventory.ini
├── group_vars/
│   └── web.yml
├── site.yml
└── roles/
    └── web/
        ├── defaults/main.yml
        ├── tasks/main.yml
        ├── handlers/main.yml
        └── templates/
            ├── index.html.j2
            └── lab.conf.j2
```

1. `roles/web/defaults/main.yml`에 `web_message: ready`, `web_environment: lab`을 둔다. `group_vars/web.yml`에는 `web_environment: local`만 두고 차이를 관찰한다.
2. 작업과 핸들러를 각각 `main.yml`로 옮긴다. 각 파일은 작업 목록으로 시작한다. 기존 play의 `tasks:`, `handlers:` 키를 함께 옮기면 목록 구조가 깨진다.
3. 템플릿을 역할 안으로 옮기고 `src`는 파일명만 지정한다. `site.yml`에는 대상 그룹, 권한 상승, `roles` 목록의 `web`을 남긴다.
4. `uri`와 응답 검증은 play의 `post_tasks`로 분리한다. `uri`는 check 모드에서 건너뛸 수 있으므로 해당 조회와 그 결과를 사용하는 검증을 한 블록에 넣고 `when: not ansible_check_mode`를 지정한다.
5. `nginx -t`와 reload도 실제 배포에서만 실행되게 한다. check 모드로는 새 설정을 실제로 읽었는지 확인할 수 없다.

A03 파일을 교체하기 전에 실행한다. 기존 templates는 비교용으로 남겨 둔다.

```bash
ansible-playbook -i inventory.ini site.yml
curl -fsSi "http://$VM_IP/"
mkdir -p roles/web/{defaults,tasks,handlers,templates}
cp templates/{index.html,lab.conf}.j2 roles/web/templates/
ls roles/web/templates
```

## 역할로 분리한 전체 예제

A03의 두 템플릿은 내용 그대로 `roles/web/templates/`로 옮긴다. 아래처럼 `web_message`를 역할 기본값에만 두면 그룹에서 따로 지정하지 않은 경우 `ready`가 적용된다.

`roles/web/defaults/main.yml`

```bash
cat > roles/web/defaults/main.yml <<'EOF'
web_message: ready
web_environment: lab
EOF
```

`group_vars/web.yml`

```bash
cat > group_vars/web.yml <<'EOF'
web_environment: local
EOF
```

`roles/web/tasks/main.yml`

```bash
cat > roles/web/tasks/main.yml <<'EOF'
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
  ansible.builtin.template:
    src: index.html.j2
    dest: /var/www/html/index.html
    owner: root
    group: root
    mode: "0644"
- name: 환경 헤더 설정
  ansible.builtin.template:
    src: lab.conf.j2
    dest: /etc/nginx/conf.d/lab.conf
    mode: "0644"
  notify: [Validate nginx, Reload nginx]
- name: 부팅 시 자동 시작 및 실행 유지
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
- name: HTTP 검사 전 설정 반영
  ansible.builtin.meta: flush_handlers
EOF
```

`roles/web/handlers/main.yml`

```bash
cat > roles/web/handlers/main.yml <<'EOF'
- name: Validate nginx
  ansible.builtin.command: /usr/sbin/nginx -t
  changed_when: false
  when: not ansible_check_mode
- name: Reload nginx
  ansible.builtin.service:
    name: nginx
    state: reloaded
  when: not ansible_check_mode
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

## 검증

```bash
ansible-playbook -i inventory.ini site.yml --syntax-check
ansible-playbook -i inventory.ini site.yml --list-tasks
ansible-playbook -i inventory.ini site.yml --check --diff
ansible-playbook -i inventory.ini site.yml
ansible-playbook -i inventory.ini site.yml -e web_message=preview --check --diff
```

- [ ] 구조만 분리한 실행에서 페이지, 헤더가 그대로이며 `changed=0`이다.
- [ ] 헤더가 `lab` 대신 `local`인 이유를 설명할 수 있다. 마지막 실행에서 예상 본문만 바뀌고 실제 페이지에는 `ready`가 남는다.
- [ ] 역할 안에 IP나 개인키 경로를 고정하지 않았다. 다음 세션에도 이 구조를 유지한다.

참고 자료는 [Ansible 역할 디렉터리 구조](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_reuse_roles.html)다.

---

[← A03 · 템플릿과 핸들러](../03_Templates_and_Handlers/guideline.md) · [전체 로드맵](../../README.md) · [A05 · Vault →](../05_Vault/guideline.md)
