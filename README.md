# Terraform과 Ansible 실습 로드맵

Fedora 노트북에서 **VM 한 대로 웹 서버를 구축한 뒤 두 대로 확장하고, Nginx로 요청을 분산**한다. 한 대가 응답하지 않을 때 서비스가 어떻게 동작하는지 관찰하고, 빈 환경에서 다시 구축한다. 로컬 과정에는 AWS 계정이 필요 없다. 회사 계정이 준비되면 마지막 두 세션에서 AWS로 옮긴다.

| 도구 | 이 과정에서 맡는 일 | 결과를 확인하는 방법 |
| --- | --- | --- |
| Terraform | HCL에 적은 VM, 디스크, 네트워크 연결을 실제 인프라와 맞춘다. 관리 중인 객체의 식별자를 state에 기록한다. | 같은 구성으로 다시 `terraform plan`을 실행해 변경이 없는지 본다. |
| cloud-init | VM 첫 부팅 때 로그인 사용자와 SSH 공개키를 준비한다. | SSH로 접속해 `cloud-init status --wait`를 확인한다. |
| Ansible | 인벤토리에 등록한 VM에 SSH로 접속해 패키지, 설정 파일, 서비스를 관리한다. | 플레이북을 다시 실행해 `changed=0`과 HTTP 응답을 확인한다. |

**첫날**에는 [T00](00_Terraform/00_Workflow/guideline.md)과 [A00](01_Ansible/00_Localhost/guideline.md)을 해 본다. 둘 다 VM이 필요 없다. KVM 패키지가 이미 있다면 [설치 후 점검](#kvm-check)부터 확인해도 된다.

## 학습 순서

각 링크는 해당 세션의 `guideline.md`다. 각 가이드 하단에서 이전·다음 세션으로 이동할 수 있다. 직접 작성할 파일, 관찰할 변화, 완료 기준을 안내한다. 각 가이드의 예제 코드는 표시된 파일명에 맞춰 저장한다. 앞 세션의 파일을 이어 쓰는 경우에는 가이드에서 지정한 작업 폴더를 유지한다.

| 순서 | 세션 | 이번에 남길 결과 |
| --- | --- | --- |
| 1 | [T00 · Terraform 작업 흐름](00_Terraform/00_Workflow/guideline.md) | 생성, 변경, 삭제 계획 읽기 |
| 2 | [T01 · HCL과 변수](00_Terraform/01_HCL/guideline.md) | 메모리 제한이 있는 VM 사양표 |
| 3 | [T02 · State와 드리프트](00_Terraform/02_State_and_Drift/guideline.md) | 직접 수정한 파일을 코드로 복구한 기록 |
| 4 | [T03 · 모듈과 반복](00_Terraform/03_Modules/guideline.md) | 이름을 키로 재사용하는 모듈 |
| 5 | [T04 · KVM 실습 준비](00_Terraform/04_KVM_Preparation/guideline.md) | 검증한 이미지와 SSH 키, libvirt 연결 |
| 6 | [T05 · VM 한 대 만들기](00_Terraform/05_Libvirt_VM/guideline.md) | SSH로 접속할 수 있는 `lab-web01` |
| 7 | [A00 · 로컬에서 시작](01_Ansible/00_Localhost/guideline.md) | 멱등성을 확인한 첫 플레이북 |
| 8 | [A01 · 인벤토리와 SSH](01_Ansible/01_Inventory_and_SSH/guideline.md) | VM에서 받은 `pong` |
| 9 | [A02 · 플레이북과 권한](01_Ansible/02_Playbooks/guideline.md) | 동작 중인 Nginx |
| 10 | [A03 · 템플릿과 핸들러](01_Ansible/03_Templates_and_Handlers/guideline.md) | 설정이 바뀔 때만 다시 읽는 웹 서버 |
| 11 | [A04 · 역할 분리](01_Ansible/04_Roles/guideline.md) | 재사용 가능한 `web` 역할 |
| 12 | [A05 · Vault](01_Ansible/05_Vault/guideline.md) | 연습용 값의 암호화와 검증 |
| 13 | [A06 · 통합 실습](01_Ansible/06_End_to_End/guideline.md) | 빈 환경에서 웹 서비스 재현 후 정리 |
| 14 | [M00 · Terraform으로 VM 두 대 만들기](02_MultiVM/00_Terraform/guideline.md) | 서버별 사양과 독립된 디스크, 한 대씩 추가·제거 |
| 15 | [M01 · 인벤토리 자동 생성](02_MultiVM/01_Inventory/guideline.md) | DHCP 주소를 반영한 Ansible 그룹 |
| 16 | [M02 · 웹 서버 동시 구성](02_MultiVM/02_Web_Cluster/guideline.md) | 어느 서버가 응답했는지 구분되는 페이지 |
| 17 | [M03 · Nginx 로드밸런싱](02_MultiVM/03_Load_Balancing/guideline.md) | 한 주소로 두 웹 서버에 요청 분산 |
| 18 | [M04 · 순차 배포](02_MultiVM/04_Rolling_Update/guideline.md) | 한 대씩 배포하고 응답 확인 |
| 19 | [M05 · 장애 복구와 재구축](02_MultiVM/05_Recovery/guideline.md) | 장애 관찰, 한 대 교체, 전체 재현과 정리 |
| AWS 1 | [T06 · 회사 AWS 환경](00_Terraform/06_AWS/guideline.md) | 계정과 계획 검토, 허용된 경우 EC2 한 대 |
| AWS 2 | [A07 · AWS에서 역할 재사용](01_Ansible/07_AWS/guideline.md) | 접속 경로 확인, 배포 검증, 비용 자원 정리 |

## 노트북 실습 환경

- **호스트**는 Fedora x86_64, RAM 8GB, SSD 여유 약 150GB를 기준으로 한다. 호스트에서 Terraform과 Ansible을 실행한다. 별도 관리 VM은 필요 없다.
- **게스트**는 Ubuntu Server 24.04 LTS 클라우드 이미지를 쓴다. 기본 과정은 1 vCPU, RAM 1536MiB, 가상 디스크 12GiB인 VM 한 대로 시작한다. GUI 없이 SSH로 접속한다. Fedora에서는 `dnf`, 게스트에서는 `apt`를 사용한다.
- **네트워크**는 libvirt의 `default` NAT와 DHCP를 사용한다. 노트북에서 사설 IP로 접근한다. 공유기 포트 포워딩은 필요 없다. 공급자 다운로드, 이미지 다운로드, 게스트 패키지 설치에는 인터넷이 필요하다.
- `free -h`의 available과 `df -h /var/lib/libvirt/images`를 확인한다. 기본 과정은 원본 이미지, 변경분, 캐시용으로 20GiB 정도의 여유를 둔다.

### 02_MultiVM 심화 과정

[A06](01_Ansible/06_End_to_End/guideline.md)에서 기본 VM을 정리한 뒤 [M00](02_MultiVM/00_Terraform/guideline.md)부터 진행한다. 기존 SSH 키와 캐시 이미지를 재사용한다. 새 VM은 각각 1 vCPU, RAM 1024MiB, 가상 디스크 10GiB로 시작한다.

```text
Fedora 노트북 · Terraform + Ansible
       │ HTTP 요청
       ▼
Nginx 프록시 :8080 ──┬── web01 :80
                     └── web02 :80
```

| 구성 | 프록시 위치 | 게스트 RAM 합계 | 가상 디스크 합계 |
| --- | --- | --- | --- |
| 2대 기본 | web01에서 웹 서버와 포트를 분리 | 2GiB | 20GiB |
| 3대 선택 | 전용 lb01 추가 | 3GiB | 30GiB |

8GB 노트북에서는 **두 대만으로 M05까지** 진행할 수 있다. M03에서 호스트의 메모리 여유와 스왑 사용 추이를 보고 세 번째 VM을 추가한다. QEMU 자체의 메모리와 이미지 캐시 공간도 필요하다. 두 대 구성에서는 web01이 프록시도 맡으므로 장애 실습은 web02에서 한다.

최종 목표는 직접 작성한 `02_MultiVM/lab/`에서 `terraform apply`로 VM과 인벤토리를 만들고, SSH 접속을 확인한 뒤 `ansible-playbook site.yml`로 전체 서비스를 구성하는 것이다. [M05](02_MultiVM/05_Recovery/guideline.md)에서 복구를 검증하고 같은 폴더에서 `terraform destroy`로 정리한다.

### 실습 파일 관리

이 README가 있는 곳을 루트로 삼는다. 각 가이드에서 지정한 `lab/`은 직접 만들 실습 디렉터리다. T05의 VM과 A01의 인벤토리는 A06까지 이어 쓴다. 셸을 새로 열면 작업 경로와 IP를 다시 확인한다.

Git을 쓴다면 아래 패턴을 프로젝트의 `.gitignore`에 먼저 추가한다. `.terraform.lock.hcl`은 공급자 버전을 재현할 수 있도록 코드와 함께 관리한다. 개인키는 처음부터 프로젝트 밖에 둔다. [Terraform의 민감한 데이터 관리](https://developer.hashicorp.com/terraform/language/state/sensitive-data)를 참고한다.

```gitignore
**/.terraform/
*.tfstate
*.tfstate.*
*.tfvars
*.tfvars.json
*.tfplan
*.qcow2
*.img
*.iso
*.pem
inventory*.ini
.vault_pass*
crash.log
```

## Fedora에서 KVM 설치하기

일반적인 DNF 기반 Fedora의 새 설치를 기준으로 한다. **아래 명령은 Fedora 호스트 터미널에서** 실행한다. KVM은 커널의 가상화 기능이고 QEMU가 VM을 실행한다. libvirt는 VM과 가상 네트워크, 저장소를 관리하며 `virsh`와 Terraform은 여기에 연결한다.

### 1. CPU 가상화 확인

```bash
uname -m
grep -Ewo 'vmx|svm' /proc/cpuinfo | sort -u
```

Intel은 `vmx`, AMD는 `svm`이 보인다. 둘 다 없다면 UEFI 설정의 Intel VT-x 또는 AMD SVM을 확인하고 재부팅한다. 아래 이미지와 명령은 x86_64용이다.

### 2. 가상화 패키지 설치

```bash
sudo dnf install @virtualization
sudo dnf install qemu-kvm qemu-img libvirt-daemon-kvm libvirt-client \
  libvirt-daemon-config-network libvirt-daemon-proxy virt-install virt-manager \
  genisoimage openssh-clients curl
```

첫 줄은 가상화 그룹을 설치한다. 두 번째 줄은 실습에 쓸 도구와 기본 네트워크 패키지까지 명시한다. `virt-manager`는 GUI로 VM 상태를 볼 때 쓰며 선택 사항이다. [Fedora KVM 패키지](https://packages.fedoraproject.org/pkgs/libvirt/libvirt-daemon-kvm/)와 [기본 네트워크 패키지](https://packages.fedoraproject.org/pkgs/libvirt/libvirt-daemon-config-network/)에서 구성 요소를 확인할 수 있다.

<a id="kvm-check"></a>
### 3. 설치 후 점검

```bash
rpm -q qemu-kvm libvirt-daemon-kvm libvirt-client libvirt-daemon-config-network
lsmod | grep kvm
ls -l /dev/kvm
sudo virt-host-validate qemu
systemctl is-active virtqemud.socket virtqemud.service libvirtd.socket libvirtd.service
virsh -c qemu:///system list --all
```

- `kvm_intel` 또는 `kvm_amd`와 `/dev/kvm`이 보이고 하드웨어 가상화 및 KVM 장치 검사가 통과하는지 본다. IOMMU 경고는 장치 패스스루를 쓰지 않는 이 실습에서 별도로 구분한다.
- `systemctl`은 지정한 순서대로 결과를 표시한다. 소켓으로 필요할 때 데몬을 시작하므로 일부 줄에 `inactive`가 나올 수 있다. `virsh`에 빈 표만 나와도 연결 성공이다. GUI에서도 같은 `QEMU/KVM` 시스템 연결을 사용한다.
- 이미 연결된다면 다음 단계로 간다. [libvirt 데몬 문서](https://libvirt.org/daemons.html)에 따라 기존 단일 데몬(`libvirtd`)과 모듈형 데몬을 구분한다. **새 모듈형 설치에서 소켓이 꺼져 있을 때만** 다음을 실행한다. 단일 데몬이 동작 중이면 이 명령을 건너뛴다.

```bash
sudo systemctl enable --now virtqemud.socket virtnetworkd.socket virtstoraged.socket \
  virtlogd.socket virtlockd.socket virtproxyd.socket
virsh -c qemu:///system list --all
```

권한 오류가 나면 데스크톱의 인증 창과 `id -nG`를 확인한다. 개인 노트북에서 해당 사용자에게 시스템 VM 전체 관리 권한을 줄 의사가 있고 Fedora의 libvirt 그룹 정책을 사용한다면 `sudo usermod -aG libvirt "$USER"` 실행 후 로그아웃하고 다시 로그인한다. Terraform은 일반 사용자로 실행한다.

### 4. 기본 네트워크와 스토리지 풀 확인

```bash
virsh -c qemu:///system net-list --all
virsh -c qemu:///system pool-list --all
```

두 표에 각각 `default`가 있고 활성 상태면 준비 완료다. 아래는 **해당 항목이 없거나 비활성일 때만** 필요한 명령이다. 같은 이름의 기존 정의나 다른 VM의 디스크는 그대로 둔다.

```bash
# 네트워크가 없을 때만 정의
virsh -c qemu:///system net-define /usr/share/libvirt/networks/default.xml
# 정의된 네트워크가 꺼져 있으면 시작
virsh -c qemu:///system net-start default
virsh -c qemu:///system net-autostart default

# 풀이 없고 이 경로를 쓰는 다른 풀이 없을 때만 정의
sudo mkdir -p /var/lib/libvirt/images
virsh -c qemu:///system pool-define-as default dir --target /var/lib/libvirt/images
# 정의된 풀이 꺼져 있으면 시작
virsh -c qemu:///system pool-start default
virsh -c qemu:///system pool-autostart default
```

`virsh -c qemu:///system net-info default`와 `virsh -c qemu:///system pool-info default`로 다시 확인한다. VPN과 대역이 겹치면 `ip route`와 `virsh -c qemu:///system net-dumpxml default`를 대조한다.

## Terraform과 Ansible 준비

```bash
terraform version
ansible --version
ansible-playbook --version
```

이미 설치되어 있으면 아래 설치 명령을 생략한다. T00에서는 Terraform 1.4 이상을 사용한다. Ansible 실습에는 `ansible-core`의 내장 모듈만 필요하다.

```bash
# Fedora DNF5에서 HashiCorp 저장소가 없을 때 한 번만 등록
sudo dnf install dnf5-plugins
sudo dnf config-manager addrepo --from-repofile=https://rpm.releases.hashicorp.com/fedora/hashicorp.repo
sudo dnf install terraform ansible-core
```

설치 참고 자료는 [HashiCorp의 Fedora 설치 절차](https://developer.hashicorp.com/terraform/tutorials/aws-get-started/install-cli)와 [Ansible 시작 안내](https://docs.ansible.com/projects/ansible/latest/getting_started/index.html)다.

## 실습을 멈추거나 끝낼 때

아래 명령은 기본 과정의 `lab-web01` 기준이다. 여러 VM을 운영할 때는 [M05의 중지·재개 및 정리 절차](02_MultiVM/05_Recovery/guideline.md)를 따른다.

- **오늘만 종료**할 때는 `virsh -c qemu:///system shutdown lab-web01` 후 `virsh -c qemu:///system domstate lab-web01`로 종료를 확인한다. 다음에는 `virsh -c qemu:///system start lab-web01`을 실행하고 DHCP 주소를 다시 조회한다. 디스크와 state는 남는다.
- **완전히 정리**할 때는 VM을 만든 T05의 `lab/`에서 `terraform state list`와 `terraform plan -destroy`로 대상을 검토한 뒤 `terraform destroy`를 실행한다. state를 먼저 지우면 관리 중인 자원을 추적하기 어렵다.
- 매 세션이 끝나면 예상한 변경, 실제 결과, 실패 원인과 해결 방법을 한 줄씩 남긴다. 인증 정보와 state 원문은 기록하지 않는다.
