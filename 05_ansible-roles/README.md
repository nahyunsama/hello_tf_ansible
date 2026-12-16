# 05_ansible-roles: Role, 템플릿, Handler, Vault

04에서 playbook 하나에 task를 줄줄이 적었다. 서버 종류가 늘어나면 이 방식은 금방 엉킨다. 이번엔 task를 **역할(Role)** 단위로 묶어서 재사용할 수 있게 만들고, Jinja2 템플릿으로 **서버마다 다른 설정 파일**을 찍어낸다.

> 🖥️ **환경 무관**: 03의 VM 3대와 인벤토리를 그대로 쓴다. (🅲 AWS는 03에서 보안 그룹에 80 포트를 열어뒀다)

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
├── guideline.md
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

👉 자세한 내용은 [guideline.md](guideline.md)
