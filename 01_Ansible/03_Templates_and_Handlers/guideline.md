# A03 · 페이지와 설정 변경을 구분하기

**목표** — 페이지 문구는 즉시 반영하고 Nginx 설정이 달라졌을 때만 설정을 다시 읽게 한다. [A01의 작업 폴더](../01_Inventory_and_SSH/guideline.md)에서 A02의 `site.yml`을 확장한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
VM_IP=$(awk '/^web01 / {split($2,a,"="); print a[2]}' inventory.ini)
echo "$VM_IP"
```

## 1. 페이지를 템플릿으로 바꾸기

- `group_vars/web.yml`에 `web_message: ready`와 `web_environment: local`을 정의한다.
- `templates/index.html.j2`의 본문에 `{{ inventory_hostname }} {{ web_message }}`를 넣는다. `inventory_hostname`은 인벤토리 별칭이므로 출력은 `web01 ready`다.
- 기존 페이지 쓰기 작업을 `ansible.builtin.template`으로 바꾼다. 대상 경로와 권한은 유지한다. 기존 본문 검증도 같은 두 변수를 조합해 검사하도록 고친다. HTML 변경에는 핸들러를 연결하지 않는다.

## 2. 응답 헤더를 설정으로 추가하기

1. 게스트의 `/etc/nginx/nginx.conf`에서 `http` 블록이 `/etc/nginx/conf.d/*.conf`를 포함하는지 확인한다.
2. `templates/lab.conf.j2`에 아래 한 줄을 작성한다. Nginx 설정의 끝에 세미콜론을 포함한다.

   ```nginx
   add_header X-Lab-Environment "{{ web_environment }}" always;
   ```

3. 템플릿을 `/etc/nginx/conf.d/lab.conf`에 모드 `"0644"`로 배포한다. 이 작업의 `notify`에 `Validate nginx`와 `Reload nginx`를 등록한다.
4. play의 `handlers`에 같은 이름으로 아래 순서대로 정의한다. 핸들러는 정의된 순서로 실행된다.
   - `Validate nginx`는 `ansible.builtin.command`로 `/usr/sbin/nginx -t`를 실행하고 `changed_when: false`로 둔다.
   - `Reload nginx`는 `ansible.builtin.service`로 `nginx`의 `state: reloaded`를 수행한다.
5. 서비스 시작 작업 다음, HTTP 검사 전에 `ansible.builtin.meta: flush_handlers`를 추가한다. 문법 검사에 실패하면 잘못된 설정이 디스크에 남을 수 있다. 템플릿을 고쳐 다시 배포하고 검사 통과 후에만 다시 읽는다.

```bash
ansible -i inventory.ini web01 -b -m ansible.builtin.command -a 'grep conf.d /etc/nginx/nginx.conf'
mkdir -p templates group_vars
cat > templates/lab.conf.j2 <<'EOF'
add_header X-Lab-Environment "{{ web_environment }}" always;
EOF
```

### 전체 예제

`group_vars/web.yml`

```bash
cat > group_vars/web.yml <<'EOF'
web_message: ready
web_environment: local
EOF
```

`templates/index.html.j2`

```bash
cat > templates/index.html.j2 <<'EOF'
{{ inventory_hostname }} {{ web_message }}
EOF
```

위의 헤더 한 줄은 `templates/lab.conf.j2`에 저장한다. A02의 플레이북은 아래 내용으로 교체한다.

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
  handlers:
    - name: Validate nginx
      ansible.builtin.command: /usr/sbin/nginx -t
      changed_when: false
      when: not ansible_check_mode
    - name: Reload nginx
      ansible.builtin.service:
        name: nginx
        state: reloaded
      when: not ansible_check_mode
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

## 3. 예상과 실제 비교하기

매번 `ansible-playbook -i inventory.ini site.yml --limit web01`을 실행하고 `curl -fsSi "http://$VM_IP/"`로 응답을 본다.

| 변경 | 예상한 결과 |
| --- | --- |
| 최초 적용 | 헤더에 `local`이 나타난다. |
| `web_message`만 변경 | 본문이 바뀌고 핸들러는 실행되지 않는다. |
| `web_environment`만 `dev`로 변경 | 문법 검사와 reload가 실행되고 헤더가 바뀐다. |
| 그대로 재실행 | `changed=0`이고 핸들러가 실행되지 않는다. |

명령행 변수는 해당 실행에만 유효하다. 마지막에는 두 변수를 모두 기본값으로 복원한다.

```bash
ansible-playbook -i inventory.ini site.yml --syntax-check
ansible-playbook -i inventory.ini site.yml
curl -fsSi "http://$VM_IP/"
ansible-playbook -i inventory.ini site.yml -e web_message=preview
curl -fsSi "http://$VM_IP/"
ansible-playbook -i inventory.ini site.yml -e web_message=preview -e web_environment=dev
curl -fsSi "http://$VM_IP/"
ansible-playbook -i inventory.ini site.yml -e web_message=preview -e web_environment=dev
ansible-playbook -i inventory.ini site.yml
curl -fsSi "http://$VM_IP/"
```

**완료 기준** — 위 네 결과를 기록하고 기본값을 `ready`, `local`로 복원해 다시 적용한다. [핸들러 실행 시점](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_handlers.html)을 설명할 수 있다.

---

[← A02 · 플레이북과 권한](../02_Playbooks/guideline.md) · [전체 로드맵](../../README.md) · [A04 · 역할 분리 →](../04_Roles/guideline.md)
