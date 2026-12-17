# 05_ansible-roles: Role, 템플릿, Handler, Vault

04에서 playbook 하나에 task를 줄줄이 적었다. 서버 종류가 늘어나면 이 방식은 금방 엉킨다. 이번엔 task를 **역할(Role)** 단위로 묶어서 재사용할 수 있게 만들고, Jinja2 템플릿으로 **서버마다 다른 설정 파일**을 찍어낸다.

> 🖥️ **환경 무관**: 03의 VM 3대와 인벤토리를 그대로 쓴다. (🅲 AWS는 03에서 보안 그룹에 80 포트를 열어뒀다)

> 04의 `site.yml`에 있던 task들을 role로 옮기고, 그 위에 nginx 웹 서버 role을 만든다.
> 매 Step마다 **두 번째 실행에서 `changed=0`**인지 확인하는 습관을 유지하자.

## 만들 구조
```
site.yml
 ├─ hosts: all  ──▶ role: common   (기본 패키지, motd 템플릿, 타임존)
 └─ hosts: web  ──▶ role: web      (nginx 설치, 사이트 설정 템플릿, index.html 템플릿, handler)

결과:
  curl http://<web1>/  →  "Hello from web1 (192.168.122.12)"
  curl http://<web2>/  →  "Hello from web2 (192.168.122.13)"
```

| Role 폴더 | 역할 |
|---|---|
| `tasks/main.yml` | 실행할 task |
| `handlers/main.yml` | 변경이 있을 때만 실행할 task (예: nginx reload) |
| `templates/*.j2` | Jinja2 템플릿 (변수가 들어간 설정 파일) |
| `defaults/main.yml` | 기본값 (**가장 약한** 변수, 밖에서 덮어쓰라고 있는 값) |
| `vars/main.yml` | role 내부 상수 (덮어쓰기 어려움) |
| `meta/main.yml` | 의존성, 메타 정보 |

## 학습 키워드
Role · `ansible-galaxy role init` · Jinja2 (`{{ }}`, `{% for %}`, filter) · `template` 모듈 · Handler · `notify` / `listen` · 변수 우선순위 · Tags · ansible-vault · `no_log` · ansible-lint

## 체크리스트
- [ ] `ansible-galaxy role init`으로 `common`, `web` role 뼈대 만들기
- [ ] `common`: 패키지 목록(defaults), motd 템플릿, 타임존
- [ ] `web`: nginx 설치, 기본 사이트 제거, 사이트 설정/`index.html` 템플릿
- [ ] `curl`로 web1, web2가 각자 다른 페이지를 보여주는지 확인
- [ ] 설정이 바뀔 때만 handler로 reload, 안 바뀌면 reload 안 함
- [ ] 잘못된 nginx 설정 → `nginx -t` handler가 reload를 막는 것 확인
- [ ] 변수 우선순위: role defaults < group_vars < host_vars < `-e`
- [ ] ansible-vault로 비밀 값 암호화, `no_log: true`
- [ ] tags로 일부만 실행 (`--tags nginx`, `--skip-tags`)
- [ ] `ansible-lint`로 검사

## 최종 파일 구조
```
05_ansible-roles/
├── README.md
├── ansible.cfg
├── site.yml
├── .vault_pass                 ← vault 비밀번호 (gitignore!)
├── group_vars/
│   ├── all/
│   │   ├── vars.yml
│   │   └── vault.yml           ← 암호화된 파일 (커밋해도 됨)
│   └── web.yml
├── host_vars/
│   └── web1.yml
└── roles/
    ├── common/
    │   ├── defaults/main.yml
    │   ├── tasks/main.yml
    │   └── templates/motd.j2
    └── web/
        ├── defaults/main.yml
        ├── tasks/main.yml
        ├── handlers/main.yml
        └── templates/
            ├── site.conf.j2
            ├── index.html.j2
            └── app.env.j2
```

## 필요한 것
- 03의 VM 3대 + `generated/hosts.ini`
- 04 실습 완료 (ansible.cfg, 멱등성, 변수 개념)

## 사용법
```bash
cd ~/program/hello_tf_ansible/05_ansible-roles
ansible-playbook site.yml --check --diff
ansible-playbook site.yml
ansible-playbook site.yml --tags nginx --limit web1
```

> 💡 여기서 만든 `common`, `web` role은 06, 07에서 **복사해서** 다시 쓴다. role을 잘 만들어두면 다음 실습이 편해진다.

---

## 0. 시작 전에

### Jinja2 맛보기
```jinja
{{ 변수 }}                          값 출력
{{ 변수 | default('없음') }}         필터: 값이 없으면 기본값
{{ 목록 | join(', ') }}              필터: 목록을 문자열로
{% if 조건 %} ... {% endif %}        조건
{% for x in 목록 %} ... {% endfor %} 반복
{# 주석 #}
```
> 💡 Terraform `templatefile`의 `%{ for }`와 하는 일은 같고 문법만 다르다.

### 현재 상태 확인
```bash
cd ~/program/hello_tf_ansible/05_ansible-roles
ansible-inventory -i ../03_terraform-multi-vm/generated/hosts.ini --graph
```

---

## Step 1. ansible.cfg

📄 `ansible.cfg`
```ini
[defaults]
inventory = ../03_terraform-multi-vm/generated/hosts.ini
roles_path = ./roles
interpreter_python = auto_silent
forks = 10
callback_result_format = yaml

[ssh_connection]
pipelining = True
```

```bash
ansible all -m ansible.builtin.ping
```

---

## Step 2. common role

### 2-1. 뼈대 만들기
```bash
mkdir -p roles
ansible-galaxy role init roles/common
tree roles/common
```
`files/`, `tests/`, `vars/` 등 안 쓰는 폴더는 지워도 된다. 이번엔 `defaults`, `tasks`, `templates`만 쓴다.

### 2-2. 기본값
📄 `roles/common/defaults/main.yml`
```yaml
common_packages:
  - htop
  - curl
  - vim
  - tree
common_timezone: Asia/Seoul
common_motd_title: "tfa lab server"
```
> 💡 **role 변수에는 role 이름을 접두사로** 붙인다 (`common_`, `web_`). 여러 role의 변수가 한곳에 모이기 때문에 이름이 겹치면 찾기 힘든 버그가 생긴다.

### 2-3. 템플릿
📄 `roles/common/templates/motd.j2`
```jinja
==================================================
 {{ common_motd_title }}
 host : {{ inventory_hostname }}
 ip   : {{ ansible_default_ipv4.address }}
 group: {{ group_names | join(', ') }}
 이 서버는 Ansible이 관리합니다. ({{ ansible_managed }})
==================================================
```

### 2-4. task
📄 `roles/common/tasks/main.yml`
```yaml
- name: 기본 패키지 설치
  ansible.builtin.apt:
    name: "{{ common_packages }}"
    state: present
    update_cache: true
    cache_valid_time: 3600

- name: 타임존 설정
  ansible.builtin.file:
    src: "/usr/share/zoneinfo/{{ common_timezone }}"
    dest: /etc/localtime
    state: link
    force: true

- name: motd
  ansible.builtin.template:
    src: motd.j2
    dest: /etc/motd
    owner: root
    group: root
    mode: "0644"
```
> role 안의 `template`, `copy`는 `src`를 자동으로 그 role의 `templates/`, `files/`에서 찾는다. 경로를 길게 쓸 필요가 없다.

> 💡 타임존은 `community.general.timezone` 모듈이 정석이지만, 이번엔 `ansible.builtin`만으로 해본다. (Step 8 보너스에서 컬렉션 설치)

### 2-5. playbook
📄 `site.yml`
```yaml
- name: 공통 설정
  hosts: all
  become: true
  roles:
    - common
```
```bash
ansible-playbook site.yml --check --diff
ansible-playbook site.yml
ansible-playbook site.yml          # 두 번째: changed=0
ansible all -a "date"
ansible all -a "cat /etc/motd"
```

---

## Step 3. web role

```bash
ansible-galaxy role init roles/web
```

📄 `roles/web/defaults/main.yml`
```yaml
web_port: 80
web_root: /var/www/tfa
web_message: "hello from role defaults"
web_color: "#2b6cb0"
```

📄 `roles/web/templates/site.conf.j2`
```jinja
# {{ ansible_managed }}
server {
    listen {{ web_port }} default_server;
    server_name _;

    root {{ web_root }};
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }

    location = /health {
        default_type text/plain;
        return 200 "ok {{ inventory_hostname }}\n";
    }
}
```

📄 `roles/web/templates/index.html.j2`
```jinja
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>{{ inventory_hostname }}</title></head>
<body style="background: {{ web_color }}; color: white; font-family: sans-serif;">
  <h1>Hello from {{ inventory_hostname }} ({{ ansible_default_ipv4.address }})</h1>
  <p>{{ web_message }}</p>
  <ul>
{% for g in group_names %}
    <li>group: {{ g }}</li>
{% endfor %}
  </ul>
</body>
</html>
```

📄 `roles/web/tasks/main.yml`
```yaml
- name: nginx 설치
  ansible.builtin.apt:
    name: nginx
    state: present
    update_cache: true
    cache_valid_time: 3600
  tags: [nginx]

- name: 기본 사이트 비활성화
  ansible.builtin.file:
    path: /etc/nginx/sites-enabled/default
    state: absent
  notify: nginx config changed
  tags: [nginx]

- name: 사이트 설정
  ansible.builtin.template:
    src: site.conf.j2
    dest: /etc/nginx/sites-available/tfa.conf
    owner: root
    group: root
    mode: "0644"
  notify: nginx config changed
  tags: [nginx]

- name: 사이트 활성화 (심볼릭 링크)
  ansible.builtin.file:
    src: /etc/nginx/sites-available/tfa.conf
    dest: /etc/nginx/sites-enabled/tfa.conf
    state: link
  notify: nginx config changed
  tags: [nginx]

- name: 웹 루트 디렉터리
  ansible.builtin.file:
    path: "{{ web_root }}"
    state: directory
    owner: www-data
    group: www-data
    mode: "0755"
  tags: [content]

- name: index.html
  ansible.builtin.template:
    src: index.html.j2
    dest: "{{ web_root }}/index.html"
    owner: www-data
    group: www-data
    mode: "0644"
  tags: [content]

- name: nginx 실행 + 자동 시작
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
  tags: [nginx]
```

📄 `site.yml`에 play 추가
```yaml
- name: 웹 서버
  hosts: web
  become: true
  roles:
    - web
```

Handler는 Step 4에서 만든다. 지금 실행하면 `notify` 대상이 없어서 에러가 난다. **일부러 한 번 실행해서 에러 메시지를 확인하고** 넘어가자.
```bash
ansible-playbook site.yml --limit web
```
✅ 예상 결과: `The requested handler 'nginx config changed' was not found ...`

---

## Step 4. Handler ⭐

📄 `roles/web/handlers/main.yml`
```yaml
- name: nginx 설정 검사
  ansible.builtin.command: nginx -t
  changed_when: false
  listen: nginx config changed

- name: nginx reload
  ansible.builtin.service:
    name: nginx
    state: reloaded
  listen: nginx config changed
```
- `notify: nginx config changed` → 이 **토픽을 `listen`하는 handler들이 정의된 순서대로** 실행된다
- 검사가 실패하면 그 호스트는 실패 처리되어 **reload가 실행되지 않는다** → 잘못된 설정으로 nginx가 죽는 걸 막는다
- handler는 play의 **마지막에 한 번만** 실행된다. task 3개가 notify 해도 reload는 1번.

```bash
ansible-playbook site.yml
```
접속 확인 (IP는 `cat ../03_terraform-multi-vm/generated/hosts.ini`)
```bash
curl http://<web1 IP>/
curl http://<web2 IP>/health
```
✅ 예상 결과: 각자 자기 이름과 IP가 들어간 페이지

### handler가 언제 실행되나
```bash
ansible-playbook site.yml                       # 1) 아무것도 안 바뀜 → handler 실행 안 됨
ansible-playbook site.yml -e web_message=hi     # 2) index.html만 바뀜 → handler 실행 안 됨 (설정이 아니니까)
ansible-playbook site.yml -e web_port=8080 --limit web1   # 3) 설정 바뀜 → 검사 + reload
curl http://<web1 IP>:8080/                     # 🅲 AWS는 보안 그룹에 8080이 없어서 안 됨 (VM 안에서 curl로 확인)
ansible-playbook site.yml --limit web1          # 원래대로 80
```

### 잘못된 설정 넣어보기 💥
`site.conf.j2`의 `listen {{ web_port }} default_server;` 줄 끝 `;`를 지우고 실행
```bash
ansible-playbook site.yml --limit web1
curl http://<web1 IP>/
```
✅ 예상 결과: `nginx 설정 검사` handler가 `failed`, reload 안 함 → **기존 nginx는 예전 설정으로 계속 서비스 중**.
> ⚠️ 하지만 잘못된 파일은 이미 서버에 써졌다. 이 상태로 서버가 재부팅되면 nginx가 안 뜬다. 고치고 다시 실행해서 맞춘다.
> 💡 단일 파일로 검사할 수 있는 설정(예: `nginx.conf` 전체, `sudoers`)이라면 `template` 모듈의 `validate:` 옵션으로 **파일을 쓰기 전에** 막을 수 있다.

---

## Step 5. 변수 우선순위 실험 ⭐

같은 변수 `web_message`를 여러 곳에 두고 누가 이기는지 본다.

📄 `group_vars/all/vars.yml`
```yaml
common_motd_title: "tfa lab server (group_vars/all)"
```

📄 `group_vars/web.yml`
```yaml
web_message: "hello from group_vars/web"
web_color: "#2f855a"
```

📄 `host_vars/web1.yml`
```yaml
web_message: "hello from host_vars/web1 (canary)"
web_color: "#c05621"
```

```bash
ansible-playbook site.yml --tags content
curl -s http://<web1 IP>/ | grep '<p>'
curl -s http://<web2 IP>/ | grep '<p>'
ansible-playbook site.yml --tags content -e 'web_message="from -e"'
curl -s http://<web1 IP>/ | grep '<p>'
```
✅ 예상 결과
| 서버 | `-e` 없음 | `-e` 있음 |
|---|---|---|
| web1 | host_vars | -e |
| web2 | group_vars/web | -e |

**자주 쓰는 우선순위** (아래로 갈수록 강함)
1. role `defaults/main.yml`
2. 인벤토리의 group_vars (all → 하위 그룹)
3. host_vars
4. play `vars:`
5. role `vars/main.yml`
6. task `vars:`
7. `-e` (extra vars): 항상 이긴다

> 💡 원칙: **role은 defaults로 "합리적인 기본값"만 정하고, 환경별 값은 group_vars/host_vars로 덮어쓴다.** `vars/main.yml`은 덮어쓰기 어려워서 꼭 필요한 상수에만 쓴다.

실험 후 `host_vars/web1.yml`은 남겨둔다 (06에서 카나리 서버 구분용으로 써도 좋다).

---

## Step 6. Vault: 비밀 값 다루기

앱이 쓸 API 토큰이 있다고 하자. 평문으로 Git에 올리면 안 된다.

### 6-1. vault 비밀번호 파일
```bash
openssl rand -base64 24 > .vault_pass
chmod 600 .vault_pass
grep vault_pass ../.gitignore      # gitignore에 있는지 꼭 확인
```
📄 `ansible.cfg`의 `[defaults]`에 추가
```ini
vault_password_file = .vault_pass
```

### 6-2. 암호화된 변수 파일
```bash
ansible-vault create group_vars/all/vault.yml
```
에디터가 열리면
```yaml
vault_app_api_token: "super-secret-token-1234"
```
```bash
cat group_vars/all/vault.yml           # $ANSIBLE_VAULT;1.1;AES256 ... 암호문
ansible-vault view group_vars/all/vault.yml
```

📄 `group_vars/all/vars.yml`에 추가
```yaml
app_api_token: "{{ vault_app_api_token }}"
```
> 💡 **간접 참조 패턴**: 실제 비밀은 `vault_` 접두사로 vault 파일에, 평문 파일에는 그걸 가리키는 변수를 둔다. `grep app_api_token`으로 찾았을 때 "이 값은 vault에 있다"는 게 바로 보인다.

### 6-3. 서버에 배포
📄 `roles/web/templates/app.env.j2`
```jinja
# {{ ansible_managed }}
APP_API_TOKEN={{ app_api_token }}
```
📄 `roles/web/tasks/main.yml`에 추가
```yaml
- name: 앱 환경 변수 파일 (비밀 포함)
  ansible.builtin.template:
    src: app.env.j2
    dest: /etc/tfa-app.env
    owner: root
    group: root
    mode: "0600"
  no_log: true
  tags: [secret]
```
```bash
ansible-playbook site.yml --tags secret --diff
ansible web1 -b -a "cat /etc/tfa-app.env"
```
- `no_log: true`: `--diff`나 `-v`에서도 비밀 값이 출력되지 않는다. (빼고 `--diff`로 실행해 보면 토큰이 화면에 찍히는 걸 볼 수 있다)

### 6-4. 비밀 값 바꾸기
```bash
ansible-vault edit group_vars/all/vault.yml
ansible-playbook site.yml --tags secret
```
> ⚠️ Vault는 **Git에 올릴 때** 비밀을 지켜줄 뿐이다. 서버에 배포된 파일은 평문이다. 그래서 `mode: "0600"`이 중요하다.

---

## Step 7. Tags, lint

```bash
ansible-playbook site.yml --list-tags
ansible-playbook site.yml --tags nginx
ansible-playbook site.yml --skip-tags secret
ansible-playbook site.yml --tags content --limit web2
```

```bash
ansible-lint
```
경고가 나오면 하나씩 읽고 고친다. 자주 나오는 것:
- `fqcn`: 모듈 이름을 `ansible.builtin.xxx`로
- `name[casing]`: task 이름은 대문자로 시작 (한글은 해당 없음)
- `yaml[truthy]`: `yes`/`no` 대신 `true`/`false`
- `no-changed-when`: command/shell에 `changed_when` 없음

---

## Step 8. 보너스

### 8-1. 컬렉션 설치
📄 `requirements.yml`
```yaml
collections:
  - name: community.general
```
```bash
ansible-galaxy collection install -r requirements.yml
ansible-doc community.general.timezone
```
`common` role의 타임존 task를 `community.general.timezone`으로 바꿔 보고, 어느 쪽이 더 읽기 좋은지 비교한다.

### 8-2. 서버 정보를 모은 페이지
`index.html.j2`에 모든 web 서버 목록을 넣어 본다. **다른 호스트의 변수**를 `hostvars`로 읽을 수 있다.
```jinja
<h2>web cluster</h2>
<ul>
{% for h in groups['web'] %}
  <li>{{ h }} - {{ hostvars[h]['ansible_host'] }}</li>
{% endfor %}
</ul>
```
> 💡 이 패턴이 06의 로드밸런서 설정(upstream 목록)과 07의 k3s 조인(server IP)에서 핵심이 된다.

---

## Step 9. 정리

```bash
ansible web -b -m ansible.builtin.apt -a "name=nginx state=absent purge=true"   # 선택
```
06으로 넘어가면 03의 VM을 destroy 하고 새로 만든다.
```bash
cd ../03_terraform-multi-vm && terraform destroy
```

---

## ✅ 정리하며 확인할 것
- [ ] role 폴더 구조(`tasks`, `handlers`, `templates`, `defaults`)의 역할을 설명할 수 있다
- [ ] handler가 언제, 몇 번 실행되는지 안다
- [ ] role defaults와 group_vars를 어떻게 나눠 쓰는지 안다
- [ ] vault 간접 참조 패턴과 `no_log`를 쓸 수 있다

👉 다음: [06_tf-ansible-pipeline](../06_tf-ansible-pipeline/README.md)
