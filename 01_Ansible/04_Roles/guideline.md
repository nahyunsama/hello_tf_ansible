# A04 · 웹 서버 구성을 역할로 분리하기

**목표** — 팀원이 다른 호스트 그룹에도 같은 웹 서버 구성을 적용할 수 있게 정리한다. [A01의 작업 폴더](../01_Inventory_and_SSH/guideline.md)에서 A03까지 동작하던 파일을 옮긴다.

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
