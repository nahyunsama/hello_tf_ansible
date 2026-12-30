# 혼자 진행하는 Terraform과 Ansible 실습

Fedora x86_64와 Bash를 기준으로 한다. [로드맵](README.md)의 순서대로 진행한다. 도구와 공급자, Ubuntu 이미지, 게스트 패키지를 내려받을 때 인터넷 연결이 필요하다. AWS 두 과정은 선택 사항이다.

## 1. 첫 터미널 준비

README.md와 세 과정 폴더가 있는 위치에서 시작한다. 새 터미널마다 아래 블록을 실행한다. 경로 확인에 실패하면 다음 명령으로 넘어가지 않는다.

```bash
export ROOT="$PWD"
ls -d "$ROOT"/{00_Terraform,01_Ansible,02_MultiVM}
uname -m
terraform version
ansible-playbook --version
```

Terraform 1.4 이상과 ansible-core가 있으면 설치를 건너뛴다. Fedora DNF5에서 HashiCorp 저장소가 없다면 처음 두 줄로 추가한다.

```bash
sudo dnf install dnf5-plugins
sudo dnf config-manager addrepo --from-repofile=https://rpm.releases.hashicorp.com/fedora/hashicorp.repo
sudo dnf install terraform ansible-core
terraform version
ansible --version
```

## 2. 어디서 시작하고 무엇을 남길까?

| 구간 | 진행 방법 | 다음 단계에 남길 것 |
| --- | --- | --- |
| [T00](00_Terraform/00_Workflow/guideline.md) ~ T03 | 세션마다 별도 lab에서 작성하고 정리 | T01의 세 tf 파일 |
| [T04](00_Terraform/04_KVM_Preparation/guideline.md) ~ T05 | [KVM 설치와 점검](README.md#kvm-check) 후 이미지와 키 준비 | 실행 중인 VM, T05 lab과 state |
| [A00](01_Ansible/00_Localhost/guideline.md) | VM 없이 먼저 해도 된다 | 로컬 파일 생성과 정리 결과 |
| [A01](01_Ansible/01_Inventory_and_SSH/guideline.md) ~ A06 | A01 lab에서 같은 인벤토리와 플레이북을 단계별로 수정 | A04 역할과 템플릿을 보존하고 A06에서 VM 삭제 |
| [M00](02_MultiVM/00_Terraform/guideline.md) ~ M05 | 공통 lab에서 웹 서버 두 대로 진행 | M05에서 삭제 후 state와 볼륨 확인 |
| [T06](00_Terraform/06_AWS/guideline.md) ~ A07 | 승인된 계정에서만 진행 | 생성했다면 A07 정리까지 확인 |

## 3. 코드 블록 읽는 방법

- 설명과 아래 실행 예제가 같은 작업이면 한 번만 수행한다. Bash 블록의 명령은 위에서부터 한 단계씩 실행한다. `cat > 파일 <<'EOF'`부터 마지막 EOF까지는 한 번에 붙여 넣는다. 따옴표가 HCL 변수와 Nginx의 달러 기호를 보호한다.
- 직접 작성한다면 두 경계 줄을 제외한 내용만 파일에 저장한다. YAML은 탭 대신 공백을 사용한다. `cat >>`는 기존 파일 끝에 추가한다. 반복 실행하면 같은 코드가 중복된다.
- 명령 뒤에 `>`만 계속 보이면 종료 줄이 빠졌는지 확인한다. 줄 맨 앞에 EOF만 입력하거나 Ctrl+C로 취소하고 블록을 다시 실행한다.
- Terraform은 현재 폴더의 모든 tf 파일을 함께 읽는다. `+`는 생성, `~`는 수정, `-`는 삭제, `-/+`는 교체다. 예상과 다르면 적용 질문에 no를 입력한다. state를 지우면 실제 자원이 남을 수 있다.
- Ansible의 PLAY RECAP에서 대상 이름과 수를 먼저 본다. unreachable과 failed는 모두 0이어야 한다. 같은 입력으로 즉시 재실행해 changed가 0인지 확인한다. 대상이 없다는 경고가 나오면 인벤토리를 먼저 고친다.

## 4. 중간부터 다시 시작하기

단일 VM이라면 아래 순서로 상태를 확인한다. VM이 꺼졌을 때만 start 줄을 실행한다. IP가 바뀌면 A01에서 inventory.ini를 다시 작성한다. 다중 VM은 [M05](02_MultiVM/05_Recovery/guideline.md)의 재개 절차를 따른다.

```bash
cd "$ROOT/00_Terraform/05_Libvirt_VM/lab"
terraform state list
virsh -c qemu:///system list --all
# lab-web01이 종료 상태일 때만
virsh -c qemu:///system start lab-web01
virsh -c qemu:///system domifaddr lab-web01 --source lease
ssh-add -l
ssh-add ~/.ssh/iac_lab
cd "$ROOT/01_Ansible/01_Inventory_and_SSH/lab"
ansible-inventory -i inventory.ini --graph
ansible -i inventory.ini web -m ansible.builtin.ping
```

| 증상 | 확인 순서 |
| --- | --- |
| Terraform 중복 선언 | `pwd`, `ls -a`로 이전 파일을 확인한다. T01에서 output.tf와 outputs.tf에 같은 출력이 있다면 하나만 남긴다. |
| 공급자 설치 실패 | `terraform providers`로 주소와 버전을 확인하고 저장소 연결을 점검한다. 초기화 성공 후 validate를 다시 실행한다. |
| SSH 접속 실패 | `virsh -c qemu:///system net-dhcp-leases default`와 인벤토리를 비교한다. 키 오류는 A01, 에이전트 오류는 T04를 따른다. |
| 웹 응답 실패 | A01 폴더에서 아래 진단을 실행한다. 설정 오류가 있으면 해당 템플릿을 고친 뒤 플레이북을 다시 적용한다. |

```bash
ansible -i inventory.ini web -b -m ansible.builtin.command -a '/usr/sbin/nginx -t'
ansible -i inventory.ini web -b -m ansible.builtin.command -a 'systemctl status nginx --no-pager'
ansible -i inventory.ini web -m ansible.builtin.uri -a 'url=http://127.0.0.1/ return_content=true'
```
