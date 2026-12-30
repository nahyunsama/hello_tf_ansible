# A05 · Vault로 연습용 변수 보호하기

**목표** — 파일에 저장된 값과 실행 중 출력되는 값을 각각 보호한다. [A01의 작업 폴더](../01_Inventory_and_SSH/guideline.md)에서 별도 플레이북으로 연습한다. 회사 비밀값과 실제 SSH 키는 사용하지 않는다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
```

## 1. 암호화 파일 만들기

```bash
mkdir -p vars
ansible-vault create vars/practice.yml
```

연습용 암호를 입력하고 편집기에 `practice_token: sample-for-lab` 한 줄을 적어 저장한다. `head -n 1 vars/practice.yml`로 `$ANSIBLE_VAULT` 헤더만 확인한다. 실습 암호는 저장소나 셸 명령에 적지 않는다.

## 2. 복호화 결과를 노출 없이 검사하기

`vault-check.yml`을 직접 작성한다. 아래 규칙을 지키면 VM이나 웹 서버에 연습용 값이 남지 않는다.

`vault-check.yml`

```bash
cat > vault-check.yml <<'EOF'
- name: 암호화된 연습용 값 검증
  hosts: localhost
  connection: local
  gather_facts: false
  vars_files:
    - vars/practice.yml
  tasks:
    - name: 값 존재 여부와 최소 길이 확인
      ansible.builtin.assert:
        that:
          - practice_token is defined
          - practice_token | length >= 8
      no_log: true
EOF
```

1. `hosts: localhost`, `connection: local`, `gather_facts: false`를 사용한다. `vars_files`에 `vars/practice.yml`을 추가한다.
2. `ansible.builtin.assert`로 `practice_token is defined`와 `practice_token | length >= 8`을 검사한다. 해당 task에 `no_log: true`를 지정한다. 값이 담긴 변수를 출력하는 debug 작업은 만들지 않는다.
3. 두 명령을 비교한다. 미리 Vault 암호를 설정하지 않은 환경에서는 첫 명령이 복호화 단계에서 실패한다.

   ```bash
   ansible-playbook -i 'localhost,' vault-check.yml
   ansible-playbook -i 'localhost,' vault-check.yml --ask-vault-pass
   ```

4. `ansible-vault edit vars/practice.yml`로 값을 짧게 바꿔 실패를 확인한 뒤 복구한다. 일반 웹 배포도 `ansible-playbook -i inventory.ini site.yml`로 다시 확인한다.

첫 편집은 `practice_token: short`, 두 번째는 `practice_token: sample-for-lab`으로 저장한다. 첫 검사는 실패하고 두 번째는 통과해야 한다.

```bash
head -n 1 vars/practice.yml
ansible-vault edit vars/practice.yml
ansible-playbook -i 'localhost,' vault-check.yml --ask-vault-pass
ansible-vault edit vars/practice.yml
ansible-playbook -i 'localhost,' vault-check.yml --ask-vault-pass
ansible-playbook -i inventory.ini site.yml
```

## 완료 기준

- [ ] Vault 암호를 제공한 경우에만 검사가 통과하고 로그에 값이 노출되지 않는다.
- [ ] 별도 플레이북만 암호화 파일을 읽으므로 기존 웹 배포에는 연습용 암호가 필요 없다.
- [ ] [Vault](https://docs.ansible.com/projects/ansible/latest/vault_guide/vault.html)가 보호하는 저장 파일과 실행 중 로그의 차이를 설명할 수 있다. 민감한 파일을 배포할 때는 해당 작업에 `diff: false`도 고려한다.

---

[← A04 · 역할 분리](../04_Roles/guideline.md) · [전체 로드맵](../../README.md) · [A06 · 통합 실습 →](../06_End_to_End/guideline.md)
