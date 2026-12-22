# A03 · 페이지와 설정 변경을 구분하기

**목표** — 페이지 문구는 즉시 반영하고 Nginx 설정이 달라졌을 때만 설정을 다시 읽게 한다. [A01의 작업 폴더](../01_Inventory_and_SSH/guideline.md)에서 A02의 `site.yml`을 확장한다.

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

## 3. 예상과 실제 비교하기

매번 `ansible-playbook -i inventory.ini site.yml --limit web01`을 실행하고 `curl -fsSi "http://$VM_IP/"`로 응답을 본다.

| 변경 | 예상한 결과 |
| --- | --- |
| 최초 적용 | 헤더에 `local`이 나타난다. |
| `web_message`만 변경 | 본문이 바뀌고 핸들러는 실행되지 않는다. |
| `web_environment`만 `dev`로 변경 | 문법 검사와 reload가 실행되고 헤더가 바뀐다. |
| 그대로 재실행 | `changed=0`이고 핸들러가 실행되지 않는다. |

**완료 기준** — 위 네 결과를 기록하고 기본값을 `ready`, `local`로 복원해 다시 적용한다. [핸들러 실행 시점](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_handlers.html)을 설명할 수 있다.

---

[← A02 · 플레이북과 권한](../02_Playbooks/guideline.md) · [전체 로드맵](../../README.md) · [A04 · 역할 분리 →](../04_Roles/guideline.md)
