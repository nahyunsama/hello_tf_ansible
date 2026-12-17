# Hello Terraform & Ansible

나현의 Terraform + Ansible 공부와 테스트 REPO

> **베이스 서버 (택 1)**: 🅰 리눅스 노트북 (KVM/libvirt) · 🅱 사내 Proxmox · 🅲 AWS
> **목표**: Terraform으로 VM을 **만들고**(Provisioning), Ansible로 VM을 **설정한다**(Configuration). 마지막에는 k3s 클러스터를 코드로 찍어낸다.

---

## 🧭 Terraform과 Ansible, 뭐가 다른가

```
            Terraform                                  Ansible
  ┌─────────────────────────────┐        ┌───────────────────────────────────┐
  │ "VM 3대, 네트워크, 방화벽이   │  IP    │ "그 VM에 nginx 깔고, 설정 파일 넣고, │
  │  있어야 한다" (인프라 선언)    │ ─────▶ │  서비스 켜라" (서버 내부 설정)        │
  └─────────────────────────────┘ 인벤토리└───────────────────────────────────┘
   상태(state) 파일로 현재 상태 추적          상태 파일 없음. 매번 접속해서 확인 (멱등성)
   API 호출 (libvirt / Proxmox / AWS)        SSH 접속 (에이전트 설치 불필요)
```

| | Terraform | Ansible |
|---|---|---|
| 주 용도 | 인프라 생성/변경/삭제 | 서버 내부 설정, 앱 배포 |
| 방식 | 선언형 (원하는 최종 상태) | 절차형에 가까운 선언형 (위에서부터 task 실행) |
| 상태 관리 | `terraform.tfstate` | 없음 (매번 실제 서버를 확인) |
| 언어 | HCL (`.tf`) | YAML (`.yml`) + Jinja2 템플릿 |
| 접속 방법 | 클라우드/하이퍼바이저 API | SSH |

---

## 🖥️ 베이스 환경 고르기

실습 내용은 같고, **VM을 만드는 부분(Terraform provider)만 환경마다 다르다.** Ansible 부분(04~)은 SSH만 되면 환경과 상관없이 똑같다.

| | 🅰 리눅스 노트북 | 🅱 사내 Proxmox | 🅲 AWS |
|---|---|---|---|
| Terraform provider | `dmacvicar/libvirt` | `bpg/proxmox` | `hashicorp/aws` |
| 비용 | 무료 | 무료 (회사 자원) | 💸 사용한 만큼 (t3.micro 기준 시간당 몇십 원 + 공인 IPv4 요금) |
| VM 생성 속도 | 빠름 (로컬 디스크) | 빠름 | 보통 (1~2분) |
| 준비 난이도 | 쉬움 (패키지 설치) | 보통 (관리자에게 API 토큰, IP 대역 받아야 함) | 보통 (IAM, 예산 알림 설정) |
| 리소스 한계 | 노트북 RAM에 좌우됨 (VM 3대 = 약 4~6GB) | 넉넉함 | 사실상 없음 (돈이 한계) |
| 네트워크 | NAT (`192.168.122.0/24`), 노트북에서만 접속 | 사내망 고정 IP | 공인 IP, 보안 그룹 필요 |
| 같이 배우는 것 | KVM, libvirt, cloud-init | 하이퍼바이저 API, 템플릿, VLAN | VPC, 서브넷, 보안 그룹, IAM, 원격 state |
| 주의할 점 | 노트북 절전/재부팅 시 VM 정지 | **남의 VM을 건드리지 않게** 이름/ID 범위 지키기 | **실습 끝나면 반드시 `terraform destroy`** |

> 💡 **추천 순서**: 처음이면 🅰 노트북으로 01~07을 한 바퀴 돌고, 같은 코드를 🅱나 🅲로 옮겨 본다. provider만 바꿔서 같은 결과가 나오는 걸 확인하면 Terraform의 "추상화"가 어디까지인지 감이 온다.

---

## 📍 진행 현황

| 단계 | 주제 | 폴더 | 상태 |
|---|---|---|---|
| 0 | 공통 준비 + 베이스 환경 준비 | - | 👉 다음 차례 |
| 1 | Terraform 기초 (인프라 없이) | [01_terraform-basics](01_terraform-basics/README.md) | ⬜ 시작 전 |
| 2 | Terraform으로 VM 1대 만들기 | [02_terraform-vm](02_terraform-vm/README.md) | ⬜ 시작 전 |
| 3 | VM 여러 대 + 모듈 + 인벤토리 생성 | [03_terraform-multi-vm](03_terraform-multi-vm/README.md) | ⬜ 시작 전 |
| 4 | Ansible 기초 (ad-hoc, playbook) | [04_ansible-basics](04_ansible-basics/README.md) | ⬜ 시작 전 |
| 5 | Ansible Role, 템플릿, Vault | [05_ansible-roles](05_ansible-roles/README.md) | ⬜ 시작 전 |
| 6 | Terraform → Ansible 파이프라인 (LB + Web) ⭐ | [06_tf-ansible-pipeline](06_tf-ansible-pipeline/README.md) | ⬜ 시작 전 |
| 7 | 종합: k3s 클러스터 코드로 만들기 ⭐ | [07_k3s-cluster](07_k3s-cluster/README.md) | ⬜ 시작 전 |

상태 표시: ⬜ 시작 전 · 👉 다음 차례 · 🟡 진행 중 · ✅ 완료

> 💡 아래 체크리스트의 `- [ ]`를 `- [x]`로 바꾸면 완료 표시가 된다. GitHub나 VS Code 미리보기(`Ctrl+Shift+V`)에서 체크박스로 보인다.

---

## ⚙️ 0단계: 공통 준비 (모든 환경)

### 도구 설치 (Fedora 기준)
- [x] Terraform 설치
  ```bash
  sudo dnf install -y dnf-plugins-core
  sudo dnf config-manager addrepo --from-repofile=https://rpm.releases.hashicorp.com/fedora/hashicorp.repo
  sudo dnf install -y terraform
  terraform version          # 1.10 이상이면 OK
  ```
  > 💡 OpenTofu(`tofu`)를 써도 이 실습은 거의 그대로 된다. 명령어의 `terraform`만 `tofu`로 바꾸면 된다.
- [x] Ansible 설치
  ```bash
  sudo dnf install -y ansible    # 또는: pipx install --include-deps ansible
  ansible --version              # ansible-core 2.17 이상 권장
  ```
- [x] 보조 도구: `sudo dnf install -y jq make git`
- [x] (선택) 린터: `pipx install ansible-lint`, VS Code 확장 `HashiCorp Terraform`, `Red Hat Ansible`

### SSH 키
- [x] 실습 전용 SSH 키 만들기 (기존 키와 섞이지 않게)
  ```bash
  ssh-keygen -t ed25519 -f ~/.ssh/tfa_lab -C "tfa-lab" -N ""
  ls ~/.ssh/tfa_lab*         # tfa_lab(개인 키), tfa_lab.pub(공개 키)
  ```
  > 공개 키(`.pub`)는 Terraform이 VM에 심어주고, 개인 키는 Ansible이 접속할 때 쓴다.

### Git 설정
- [x] 루트 [`.gitignore`](.gitignore) 확인 (**state 파일과 비밀 값이 커밋되면 안 된다**)
  ```gitignore
  # Terraform
  .terraform/
  *.tfstate
  *.tfstate.*
  *.tfvars
  !*.tfvars.example
  crash.log
  crash.*.log
  generated/      # 03, 06, 07에서 만드는 인벤토리
  out/            # 01에서 만드는 파일

  # Ansible
  *.retry
  .vault_pass
  kubeconfig
  ```
  > ⚠️ `terraform.tfstate`에는 비밀번호, 토큰, IP 같은 민감한 값이 **평문**으로 들어간다. `.terraform.lock.hcl`은 커밋한다 (provider 버전 고정용).

### 공통 규칙
| 항목 | 값 |
|---|---|
| VM 이름 접두사 | `tfa-` (Terraform + Ansible). 사내 Proxmox에서 내 VM을 구분하는 용도 |
| OS | Ubuntu 24.04 LTS (noble) cloud image |
| 접속 계정 | `ubuntu` (sudo 비밀번호 없음) |
| SSH 키 | `~/.ssh/tfa_lab` |
| 태그/라벨 | `Project=hello_tf_ansible`, `ManagedBy=terraform` |

---

## 🅰 베이스 환경: 리눅스 노트북 (KVM + libvirt)

노트북 안에 VM을 띄운다. 돈이 안 들고 빠르지만, **노트북 RAM이 곧 한계**다.

### 준비
- [x] CPU 가상화 지원 확인: `grep -Ec '(vmx|svm)' /proc/cpuinfo` (0보다 크면 OK, 0이면 BIOS에서 VT-x/AMD-V 켜기)
- [x] KVM/libvirt 설치
  ```bash
  sudo dnf install -y @virtualization genisoimage   # genisoimage: cloud-init ISO 생성용(mkisofs)
  sudo usermod -aG libvirt $USER                     # 적용하려면 로그아웃 후 재로그인
  ```
- [x] libvirt 동작 확인 (보통 소켓 활성화로 자동 시작된다. 안 되면 `sudo systemctl enable --now libvirtd`)
  ```bash
  virsh -c qemu:///system list --all
  virsh -c qemu:///system net-list --all     # default 네트워크가 active
  virsh -c qemu:///system pool-list --all    # default 스토리지 풀이 active
  ```
- [x] `default` 스토리지 풀이 없으면 만들기
  ```bash
  virsh -c qemu:///system pool-define-as default dir --target /var/lib/libvirt/images
  virsh -c qemu:///system pool-start default
  virsh -c qemu:///system pool-autostart default
  ```
- [x] `default` 네트워크가 inactive면: `virsh -c qemu:///system net-start default && virsh -c qemu:///system net-autostart default`
- [x] (선택) GUI로 보기: `sudo dnf install -y virt-manager`
- [x] (선택) Ubuntu cloud image 미리 받아두기 (매 실습마다 600MB를 받지 않게)
  ```bash
  mkdir -p ~/images && curl -L -o ~/images/noble-server-cloudimg-amd64.img \
    https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
  ```

### 특징 & 주의
- VM은 NAT 네트워크(`192.168.122.0/24`)에 붙고 DHCP로 IP를 받는다. **노트북에서만** 접속할 수 있다.
- `qemu:///system`(시스템 전체)과 `qemu:///session`(사용자별)은 서로 다른 세상이다. 이 실습은 항상 `qemu:///system`을 쓴다.
- Terraform libvirt provider는 **0.8.x를 고정**해서 쓴다. 0.9부터 스키마가 크게 바뀌어서 인터넷 예제 대부분이 안 맞는다.

### 정리
```bash
terraform destroy                                 # 실습 폴더에서
virsh -c qemu:///system list --all | grep tfa-    # 남은 VM 확인
virsh -c qemu:///system vol-list default | grep tfa-   # 남은 디스크 확인
```

---

## 🅱 베이스 환경: 사내 Proxmox

회사 Proxmox VE에 VM을 띄운다. 자원은 넉넉하지만 **공용 자원**이므로 규칙을 지켜야 한다.

### 관리자에게 받을 것 (먼저 요청!)
- [ ] Proxmox 주소: `https://<pve-host>:8006/`
- [ ] **API 토큰**: `tfa@pve!terraform=<UUID>` 형태 (내 계정 비밀번호를 Terraform에 넣지 않는다)
- [ ] 권한 범위: 가능하면 **나만 쓰는 Pool**(`tfa-lab`)에만 VM 권한 + 사용할 스토리지/브리지 권한
  - 필요한 권한 목록은 [bpg/proxmox provider 문서](https://registry.terraform.io/providers/bpg/proxmox/latest/docs)의 권한 안내를 관리자와 같이 보면서 정한다.
- [ ] 사용할 **노드 이름** (예: `pve01`), **스토리지** (디스크용 예: `local-lvm`, 이미지용 예: `local`), **브리지/VLAN** (예: `vmbr0`, VLAN 100)
- [ ] **VMID 범위** (예: `9100~9199`): 남의 VM과 ID가 겹치지 않게
- [ ] **고정 IP 몇 개** (최소 3개, 07단계까지 하려면 3~4개) + 게이트웨이 + DNS
  - DHCP가 있어도 고정 IP를 추천한다. Ubuntu cloud image에는 qemu-guest-agent가 없어서 Terraform이 DHCP IP를 알아낼 방법이 마땅치 않다.

> 💡 관리자가 직접 토큰을 만든다면 대략 이런 흐름이다 (권한은 협의한 대로).
> ```bash
> pveum pool add tfa-lab
> pveum user add tfa@pve
> pveum role add TfaLab -privs "<협의한 권한 목록>"
> pveum acl modify /pool/tfa-lab -user tfa@pve -role TfaLab
> pveum user token add tfa@pve terraform --privsep 0     # 출력되는 secret은 한 번만 보여준다
> ```

### 준비
- [ ] 노트북에서 API 접속 확인
  ```bash
  export PVE_TOKEN='tfa@pve!terraform=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx'
  curl -sk -H "Authorization: PVEAPIToken=$PVE_TOKEN" https://<pve-host>:8006/api2/json/version | jq
  curl -sk -H "Authorization: PVEAPIToken=$PVE_TOKEN" https://<pve-host>:8006/api2/json/nodes | jq '.data[].node'
  ```
- [ ] 받은 고정 IP로 노트북 → VM 대역 SSH가 되는지 네트워크 확인 (사내 방화벽, VPN)
- [ ] 토큰은 환경 변수나 `terraform.tfvars`(gitignore됨)에만 둔다

### 특징 & 주의
- ⚠️ **`terraform destroy`는 state에 있는 것만 지운다.** 그래도 실수로 남의 VM ID를 쓰면 apply가 실패하거나 사고가 난다. VMID 범위와 `tfa-` 접두사를 꼭 지킨다.
- 사내 인증서가 자체 서명이면 provider에 `insecure = true`가 필요하다.
- Ubuntu cloud image를 Proxmox 스토리지에 내려받는 것도 Terraform으로 한다 (`proxmox_virtual_environment_download_file`).

### 정리
```bash
terraform destroy
# Proxmox UI에서 Pool `tfa-lab`이 비었는지 확인
```

---

## 🅲 베이스 환경: AWS

EC2 인스턴스를 띄운다. 진짜 클라우드 네트워크(VPC, 보안 그룹)를 같이 배울 수 있지만 **돈이 나간다.**

### 준비
- [ ] **예산 알림부터** 만들기: Billing → Budgets → 월 $10 같은 작은 예산 + 이메일 알림
- [ ] 루트 계정 말고 실습용 IAM 사용자(또는 IAM Identity Center SSO)를 만든다. 실습 기간에는 `AdministratorAccess`도 괜찮지만, 키를 절대 Git에 올리지 않는다.
- [ ] AWS CLI v2 설치 & 프로필 설정
  ```bash
  sudo dnf install -y awscli2
  aws configure --profile tfa          # 또는 aws configure sso --profile tfa
  aws sts get-caller-identity --profile tfa
  ```
- [ ] 리전 정하기: `ap-northeast-2` (서울)
- [ ] 내 공인 IP 확인 (보안 그룹에서 SSH를 나한테만 열기 위해): `curl -s https://checkip.amazonaws.com`

### 특징 & 주의
- 💸 **실습이 끝나면 그날 바로 `terraform destroy`**. 다음 날 `terraform apply`로 다시 만들면 된다. 그게 IaC를 쓰는 이유다.
- EC2 외에 **공인 IPv4 주소, EBS 볼륨, NAT Gateway(이 실습에선 안 씀)**도 요금이 나온다.
- 모든 리소스에 `default_tags`로 `Project=hello_tf_ansible` 태그를 붙여서, 남은 리소스를 찾기 쉽게 한다.
- 원격 state(S3 backend)는 03단계에서 해본다.

### 정리
```bash
terraform destroy
# 남은 리소스 찾기 (태그 기준)
aws resourcegroupstaggingapi get-resources --profile tfa --region ap-northeast-2 \
  --tag-filters Key=Project,Values=hello_tf_ansible --query 'ResourceTagMappingList[].ResourceARN'
```

---

## 1️⃣ 1단계: Terraform 기초 (인프라 없이)

**학습 키워드**: HCL · Provider · init/plan/apply/destroy · State · Variable/Output · count vs for_each

**실습 폴더**: [01_terraform-basics](01_terraform-basics/README.md) (환경 무관)

- [ ] `local`, `random` provider로 파일 만들기: init → plan → apply → destroy 흐름
- [ ] `terraform.tfstate` 들여다보기, `terraform state list/show`
- [ ] variable, output, `terraform.tfvars`, `-var` 우선순위
- [ ] count로 만든 목록에서 중간 하나를 빼면 생기는 일 vs for_each
- [ ] 드리프트: 파일을 수동으로 지우고 plan
- [ ] 일부러 망가뜨리기: state 파일을 지우면 Terraform은 무엇을 "잊는가"

---

## 2️⃣ 2단계: Terraform으로 VM 1대 만들기

**학습 키워드**: Provider 인증 · cloud-init · data source · `-/+` 교체 vs `~` 변경 · 드리프트

**실습 폴더**: [02_terraform-vm](02_terraform-vm/README.md) (환경별 코드가 다름)

- [ ] 내 환경의 provider로 Ubuntu VM 1대 생성, SSH 접속
- [ ] cloud-init으로 SSH 키, 호스트 이름 넣기, `cloud-init status --wait`
- [ ] 스펙(CPU/메모리/인스턴스 타입) 변경 → 제자리 변경인지 재생성인지 plan으로 확인
- [ ] 콘솔/virsh에서 수동으로 바꾼 뒤 `terraform plan -refresh-only`로 드리프트 감지
- [ ] destroy 후 남은 리소스 없는지 확인

---

## 3️⃣ 3단계: VM 여러 대 + 모듈 + 인벤토리 생성

**학습 키워드**: for_each · locals · Module · `moved` 블록 · templatefile · 원격 state

**실습 폴더**: [03_terraform-multi-vm](03_terraform-multi-vm/README.md)

- [ ] map 변수 + for_each로 `lb1`, `web1`, `web2` 3대 만들기
- [ ] VM 코드를 모듈(`modules/vm`)로 분리, `moved` 블록으로 **재생성 없이** 리팩터링
- [ ] `templatefile`로 Ansible 인벤토리(`generated/hosts.ini`) 자동 생성
- [ ] VM 하나 추가/삭제했을 때 인벤토리가 같이 바뀌는 것 확인
- [ ] (🅲 AWS) S3 backend + `use_lockfile`로 원격 state, 두 터미널에서 동시 apply → 락 확인

> 💡 03에서 만든 VM 3대는 **04, 05 실습에서 그대로 쓴다.** (🅲 AWS는 그날 끝나면 destroy, 다음 날 apply)

---

## 4️⃣ 4단계: Ansible 기초

**학습 키워드**: Inventory · ansible.cfg · ad-hoc · Module · 멱등성 · Playbook · `--check --diff` · 변수

**실습 폴더**: [04_ansible-basics](04_ansible-basics/README.md) (03의 VM 사용)

- [ ] 03에서 만든 인벤토리로 `ansible all -m ping`
- [ ] ad-hoc 명령으로 패키지 설치, facts 보기
- [ ] 같은 명령을 두 번 실행해서 `changed` → `ok` (멱등성), `shell`은 왜 항상 changed인지
- [ ] 첫 playbook: 패키지, 사용자, 파일, 서비스
- [ ] `--check --diff`, `--limit`, `-v`로 실행 전 확인
- [ ] group_vars/host_vars, loop, when, register
- [ ] 일부러 망가뜨리기: VM 하나를 끈 상태로 playbook 실행 (UNREACHABLE)

---

## 5️⃣ 5단계: Ansible Role, 템플릿, Vault

**학습 키워드**: Role · Jinja2 Template · Handler · 변수 우선순위 · Tags · ansible-vault

**실습 폴더**: [05_ansible-roles](05_ansible-roles/README.md) (03의 VM 사용)

- [ ] `common`, `web` role 만들기 (`ansible-galaxy role init`)
- [ ] Jinja2 템플릿으로 서버마다 다른 nginx 페이지 만들기
- [ ] 설정이 바뀔 때만 nginx reload (handler)
- [ ] role defaults vs group_vars vs `-e` 우선순위 실험
- [ ] ansible-vault로 비밀 값 암호화, `no_log`
- [ ] tags로 일부만 실행, `ansible-lint`

---

## 6️⃣ 6단계: Terraform → Ansible 파이프라인 ⭐

**구성**: 브라우저 → LB(nginx) → web1, web2 (nginx)

**학습 키워드**: 엔드투엔드 자동화 · `wait_for_connection` · Makefile · Rolling update(`serial`) · Dynamic Inventory

**실습 폴더**: [06_tf-ansible-pipeline](06_tf-ansible-pipeline/README.md)

- [ ] 03의 VM을 destroy하고, **명령 한 번**(`make up`)으로 VM 생성 + 설정까지 끝내기
- [ ] LB를 통해 web1, web2에 번갈아 접속되는지 확인
- [ ] (🅲 AWS) 보안 그룹: 80은 LB만 외부 공개, web은 LB 보안 그룹에서만 허용
- [ ] `serial: 1`로 무중단 업데이트, 그동안 curl 루프로 확인
- [ ] web2를 `terraform apply -replace`로 새로 만들고 Ansible로 다시 맞추기 ("가축처럼 다루기")
- [ ] `make down` 후 `make up`으로 처음부터 재현되는지 확인
- [ ] (보너스) 정적 인벤토리 파일 대신 Dynamic Inventory 플러그인 (🅱 `community.proxmox`, 🅲 `amazon.aws.aws_ec2`)

---

## 7️⃣ 7단계: 종합 — k3s 클러스터 코드로 만들기 ⭐

**구성**: k3s server 1대 + agent 2대

**학습 키워드**: 노드 간 토큰 전달(`slurp`, `hostvars`) · `creates`로 멱등성 · `fetch` · 버전 고정 · 롤링 업그레이드

**실습 폴더**: [07_k3s-cluster](07_k3s-cluster/README.md)

- [ ] Terraform으로 VM 3대 (🅲 AWS는 노드 간 통신용 보안 그룹 규칙 추가)
- [ ] Ansible로 k3s server 설치 → 토큰 읽기 → agent 2대 조인
- [ ] kubeconfig를 노트북으로 가져와서 `kubectl get nodes` (3 nodes Ready)
- [ ] [hello_k8s 00_podinfo/01-basic-deploy](../hello_k8s/00_podinfo/01-basic-deploy/guideline.md)를 이 클러스터에 배포
- [ ] k3s 버전 변수만 바꿔서 노드 하나씩 롤링 업그레이드
- [ ] agent 하나를 destroy → apply → playbook으로 다시 조인
- [ ] `make down && make up`으로 클러스터를 통째로 다시 만들기

---

## 📌 참고 사항

### 단계별 필요 리소스

| 단계 | VM 수 | VM당 스펙 | 🅲 AWS 인스턴스 타입 |
|---|---|---|---|
| 1 | 0 | - | - |
| 2 | 1 | 1~2 CPU / 1~2GB | t3.micro |
| 3~6 | 3 | 1 CPU / 1GB | t3.micro |
| 7 | 3 | 2 CPU / 2GB (server), 1~2 CPU / 2GB (agent) | t3.small |

### 자주 쓰는 명령어

**Terraform**
- `terraform init`: provider 내려받기, backend 설정 (`-upgrade`로 provider 업데이트)
- `terraform fmt -recursive` / `terraform validate`: 포맷 정리, 문법 확인
- `terraform plan` / `terraform apply` / `terraform destroy`
- `terraform plan -refresh-only`: 실제 인프라와 state 차이만 보기 (드리프트)
- `terraform apply -replace='<주소>'`: 특정 리소스만 다시 만들기
- `terraform state list` / `terraform state show <주소>`
- `terraform output -json | jq`
- `terraform console`: 표현식, 함수 테스트

**Ansible**
- `ansible-inventory --graph` / `ansible-inventory --host <name>`
- `ansible all -m ping`
- `ansible-playbook site.yml --check --diff`: 바뀔 내용만 미리 보기
- `ansible-playbook site.yml --limit web1 --tags nginx -v`
- `ansible-doc <module>`: 모듈 사용법 (예: `ansible-doc ansible.builtin.apt`)
- `ansible-vault create/edit/view <file>`

### 문제 해결 메모
| 증상 | 확인할 것 |
|---|---|
| SSH가 안 됨 | `ssh -i ~/.ssh/tfa_lab -v ubuntu@<ip>`, cloud-init이 끝났는지 (`cloud-init status --wait`) |
| `Could not get lock /var/lib/dpkg/lock-frontend` | 부팅 직후 cloud-init이 apt를 돌리는 중. 기다리거나 playbook 앞에 `cloud-init status --wait` |
| `Host key verification failed` | VM을 다시 만들면 호스트 키가 바뀐다: `ssh-keygen -R <ip>` |
| Terraform `Error acquiring the state lock` | 다른 apply가 진행 중인지 확인. 확실히 아니면 `terraform force-unlock <ID>` |
| apply 도중 실패 | 당황하지 말고 다시 `plan`. 만들어진 것까지는 state에 남아 있다 |
