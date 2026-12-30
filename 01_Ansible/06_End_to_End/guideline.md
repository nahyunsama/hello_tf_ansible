# A06 · VM을 지웠다가 웹 서버까지 복구하기

**목표** — 새 VM에서 수동 설정 없이 같은 웹 서비스를 재현하고 모든 실습 자원을 정리한다. 실습용 VM 안의 데이터가 삭제되므로 보관할 내용은 미리 호스트로 옮긴다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
VM_IP=$(awk '/^web01 / {split($2,a,"="); print a[2]}' inventory.ini)
echo "$VM_IP"
```

## 1. 기준선 기록

호스트에서 터미널 두 개를 연다. **T**는 [T05](../../00_Terraform/05_Libvirt_VM/guideline.md)의 `lab/`, **A**는 [A01](../01_Inventory_and_SSH/guideline.md)의 `lab/`이다.

| 터미널 | 실행 | 기대 결과 |
| --- | --- | --- |
| T | `terraform plan` | 변경 없음 |
| A | `ansible-playbook -i inventory.ini site.yml` | `changed=0`, `failed=0` |
| A | `curl -fsSi "http://$VM_IP/"` | 200, 실습 헤더와 본문 |

주소 변수가 비어 있으면 A01에서처럼 현재 VM의 IPv4를 다시 입력한다.

## 2. 어느 도구가 어떤 차이를 발견할까?

A에서 아래 명령으로 실습용 페이지만 바꾼다. 실행 전 `ansible -i inventory.ini web01 --list-hosts`로 한 대인지 확인한다.

```bash
ansible -i inventory.ini web01 -b -m ansible.builtin.copy \
  -a 'dest=/var/www/html/index.html content=manual mode=0644'
```

T에서 `terraform plan`, A에서 `ansible-playbook -i inventory.ini site.yml --check --diff`를 비교한다. Terraform이 관리하는 도메인 설정과 Ansible이 관리하는 게스트 파일 중 어디에 차이가 생겼는지 적는다. A에서 일반 실행으로 복구한다.

## 3. 새 VM에서 재현하기

1. T에서 `terraform state list`와 `terraform plan -destroy`를 확인한다. T05의 다섯 리소스만 삭제 대상이어야 한다. `terraform destroy`로 정리하고 VM이 사라졌는지 확인한다.
2. T에서 같은 코드로 `terraform plan`, `terraform apply`를 실행한다. `virsh -c qemu:///system domifaddr lab-web01 --source lease`로 새 주소를 찾는다.
3. A에서 새 주소와 호스트 키를 확인하고 [A01](../01_Inventory_and_SSH/guideline.md)의 접속 절차를 반복한다. `VM_IP`와 `inventory.ini`를 갱신한다. `cloud-init status --wait` 완료 후 `ping`까지 확인한다.
4. A에서 `ansible-playbook -i inventory.ini site.yml --limit web01`을 두 번 실행한다. 첫 실행의 변경 건수와 두 번째 결과를 비교한다. `curl -fsSi "http://$VM_IP/"`의 본문과 실습 헤더를 기준선과 대조한다.

T 터미널에서 1~2번을 실행한다. 삭제 범위를 먼저 확인한다.

```bash
cd "$ROOT/00_Terraform/05_Libvirt_VM/lab"
terraform state list
terraform plan -destroy
terraform destroy
virsh -c qemu:///system list --all
terraform plan
terraform apply
virsh -c qemu:///system domifaddr lab-web01 --source lease
```

A 터미널에서 3~4번을 실행한다. SSH 경고가 나오면 A01의 신원 확인 절차를 마친 뒤 계속한다.

```bash
read -rp '새 VM IPv4 > ' VM_IP
ssh -i ~/.ssh/iac_lab "ubuntu@$VM_IP" 'cloud-init status --wait && hostname'
```

편집기에서 VM_IPV4를 방금 확인한 새 주소로 바꿔 저장한다.

`inventory.ini`

```ini
[web]
web01 ansible_host=VM_IPV4 ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/iac_lab
```

```bash
ansible -i inventory.ini web -m ansible.builtin.ping
ansible-playbook -i inventory.ini site.yml --limit web01
ansible-playbook -i inventory.ini site.yml --limit web01
```

### 재구축 후 응답 자동 비교

A 터미널에서 A04 기본값으로 복구했을 때의 검사 예제다. 첫 줄은 본문을, 두 번째 줄은 헤더를 검사한다. 둘 다 일치하면 성공 문구가 나온다.

```bash
curl -fsS "http://${VM_IP:?주소를 설정한다}/" | grep -Fx 'web01 ready' &&
curl -fsSI "http://$VM_IP/" | tr -d '\r' | grep -Fix 'X-Lab-Environment: local' &&
echo '재구축 검증 성공'
```

## 4. 실습 종료

T에서 다시 삭제 계획을 살피고 `terraform destroy`를 실행한다. 아래 세 가지를 확인한다.

```bash
terraform plan -destroy
terraform destroy
terraform state list
virsh -c qemu:///system list --all
virsh -c qemu:///system vol-list default
```

- [ ] state가 비었고 `lab-web01` 도메인과 이 실습의 볼륨이 남지 않았다. 기존 네트워크와 풀은 유지된다.
- [ ] 캐시 이미지, SSH 키, 코드, 공급자 잠금 파일의 보관 여부를 결정했다. 재실습 시 이미지와 키를 재사용할 수 있다.
- [ ] 재생성 후 수동으로 수정해야 했던 항목을 기록했다. 다음 개선 과제로 Terraform의 [주소 데이터 소스](https://github.com/dmacvicar/terraform-provider-libvirt#getting-domain-ip-addresses)를 이용해 인벤토리 주소 갱신을 자동화하는 방법을 설계해 본다.

여기까지가 단일 VM 과정이다. [M00](../../02_MultiVM/00_Terraform/guideline.md)에서 VM 두 대로 확장한다. 전용 SSH 키와 캐시 이미지는 남겨 두면 다시 쓸 수 있다. 회사 계정이 준비됐다면 [T06](../../00_Terraform/06_AWS/guideline.md)으로 바로 이동해도 된다.

---

[← A05 · Vault](../05_Vault/guideline.md) · [전체 로드맵](../../README.md) · [M00 · Terraform으로 VM 두 대 만들기 →](../../02_MultiVM/00_Terraform/guideline.md)
