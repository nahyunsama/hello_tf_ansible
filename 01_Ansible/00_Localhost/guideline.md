# A00 · 내 노트북에서 멱등성 확인하기

**목표** — 같은 선언을 반복해도 원하는 상태가 이미 맞으면 변경이 일어나지 않는 성질을 관찰한다. 이 세션에서만 Fedora 자체를 대상으로 하며, 관리자 권한 없이 전용 폴더 안의 파일 하나만 만진다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/00_Localhost/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/00_Localhost/lab"
```

## 실습

아래 명령의 `localhost,` 끝 쉼표는 한 호스트짜리 목록을 의미한다. `-c local`은 SSH 없이 로컬에서 실행한다.

```bash
ansible --version
ansible localhost -i 'localhost,' -c local -m ansible.builtin.ping
ansible-doc ansible.builtin.copy
```

`pong`을 확인한 뒤 `hello.yml`을 직접 작성한다. 한 번의 실행에서 특정 호스트에 적용할 일들을 묶은 단위를 play라고 하며, 각 작업은 task라고 한다.

```bash
cat > hello.yml <<'EOF'
---
- name: 로컬 파일 관리
  hosts: localhost
  connection: local
  gather_facts: false
  tasks:
    - name: 실습 폴더에 인사말 저장
      ansible.builtin.copy:
        dest: "{{ playbook_dir }}/hello.txt"
        content: "hello, Ansible\n"
        mode: "0644"
EOF
```

1. `ansible-playbook -i 'localhost,' hello.yml --syntax-check`로 YAML과 플레이북 구조를 검사한다.
2. `ansible-playbook -i 'localhost,' hello.yml --check --diff`로 차이를 예측한다. `ls`로 파일이 아직 없는지 확인한다.
3. `ansible-playbook -i 'localhost,' hello.yml`을 두 번 실행한다. 각 실행 마지막의 `PLAY RECAP`에서 `changed`를 비교한다.
4. `hello.txt`를 손으로 수정한다. 다시 실행하면 어느 내용이 남는지 예측하고 확인한다.

1~3번 실행 순서

```bash
ansible-playbook -i 'localhost,' hello.yml --syntax-check
ansible-playbook -i 'localhost,' hello.yml --check --diff
ls -l
ansible-playbook -i 'localhost,' hello.yml
cat hello.txt
ansible-playbook -i 'localhost,' hello.yml
```

## 파일 복구 실험

첫 두 번의 실행이 끝난 후 `lab/`에서 다음을 실행한다. 차이에는 수동으로 적은 줄이 삭제되고 인사말이 복원되는 과정이 보인다.

```bash
printf 'manual edit\n' > hello.txt
ansible-playbook -i 'localhost,' hello.yml --diff
cat hello.txt
ansible-playbook -i 'localhost,' hello.yml
```

## 연습 파일 정리

`cleanup.yml`

```bash
cat > cleanup.yml <<'EOF'
- name: 실습 파일 정리
  hosts: localhost
  connection: local
  gather_facts: false
  tasks:
    - name: 인사말 파일 삭제
      ansible.builtin.file:
        path: "{{ playbook_dir }}/hello.txt"
        state: absent
EOF
```

`ansible-playbook -i 'localhost,' cleanup.yml`을 두 번 실행한다. 두 번째에는 파일이 이미 없으므로 `changed=0`이다.

```bash
ansible-playbook -i 'localhost,' cleanup.yml
ansible-playbook -i 'localhost,' cleanup.yml
test ! -e hello.txt && echo '정리 완료'
```

## 완료 기준 및 정리

- [ ] 처음에는 `changed=1`, 변경 없는 두 번째는 `changed=0`, 수동 수정 후에는 다시 `changed=1`이다.
- [ ] T02에서 Terraform이 파일을 추적한 방식과 Ansible이 실행 시 파일 내용을 비교하는 방식을 설명할 수 있다.
- [ ] 별도의 정리 플레이북에서 `ansible.builtin.file`의 `path`를 같은 파일로, `state`를 `absent`로 설정해 연습 파일만 지웠다.

다음 세션부터는 [T05](../../00_Terraform/05_Libvirt_VM/guideline.md)의 게스트를 대상으로 한다.

---

[← T05 · VM 한 대 만들기](../../00_Terraform/05_Libvirt_VM/guideline.md) · [전체 로드맵](../../README.md) · [A01 · 인벤토리와 SSH →](../01_Inventory_and_SSH/guideline.md)
