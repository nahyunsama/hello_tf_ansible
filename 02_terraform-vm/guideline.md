# 02_terraform-vm: Terraform으로 VM 1대 만들기

01에서 파일을 만들었다면, 이번엔 **진짜 VM**을 만든다. 내가 고른 베이스 환경의 provider로 Ubuntu VM 1대를 띄우고 SSH로 접속하는 것이 목표다.

> 🖥️ **환경별로 코드가 다르다.** 아래 Step 2~4에서 🅰 / 🅱 / 🅲 중 내 환경 부분만 따라 하면 된다. 나머지 Step은 공통이다.

> 다른 환경 코드도 한 번 훑어보자. "VM 1대"를 만드는 데 필요한 것이 환경마다 얼마나 다른지 비교하는 것도 공부다.

## 만들 구조
```
              terraform apply
노트북 ─────────────────────────▶ 🅰 libvirt  /  🅱 Proxmox API  /  🅲 AWS API
  │                                       │
  │                                       ▼
  │                              ┌──────────────────┐
  │                              │ tfa-vm1          │
  │                              │ Ubuntu 24.04     │
  │                              │ + cloud-init     │  ← SSH 공개 키, 호스트 이름 주입
  │                              └──────────────────┘
  └── ssh -i ~/.ssh/tfa_lab ubuntu@<IP> ──────┘
```

| 환경 | 만들어지는 리소스 |
|---|---|
| 🅰 노트북 | 베이스 이미지 볼륨, VM 디스크 볼륨(베이스를 복제), cloud-init ISO, 도메인(VM) |
| 🅱 Proxmox | 클라우드 이미지 다운로드(스토리지), VM (cloud-init 드라이브 포함) |
| 🅲 AWS | VPC, 서브넷, 인터넷 게이트웨이, 라우팅 테이블, 보안 그룹, 키 페어, EC2 |

## 학습 키워드
Provider 인증 · cloud-init · `templatefile` · data source · `sensitive` 변수 · `~` 변경 vs `-/+` 재생성 · `-refresh-only` 드리프트

## 체크리스트
- [ ] provider 설정과 인증 (🅰 `qemu:///system` / 🅱 API 토큰 / 🅲 AWS 프로필)
- [ ] Ubuntu cloud image로 VM 1대 생성 (`tfa-vm1`)
- [ ] output으로 IP 출력, `ssh -i ~/.ssh/tfa_lab ubuntu@<IP>` 접속
- [ ] VM 안에서 `cloud-init status --wait`, 호스트 이름, 디스크 크기 확인
- [ ] 스펙(메모리 / 인스턴스 타입) 변경 → plan이 `~`인지 `-/+`인지 확인
- [ ] 이름이나 이미지 변경 → 재생성(`forces replacement`) 확인
- [ ] 콘솔/virsh에서 수동 변경 → `terraform plan -refresh-only`로 드리프트 감지
- [ ] 일부러 망가뜨리기: 잘못된 토큰/프로필, 없는 SSH 키 경로
- [ ] `terraform destroy` 후 남은 리소스 없는지 환경별로 확인

## 최종 파일 구조
```
02_terraform-vm/
├── README.md
├── versions.tf                ← provider 버전 (환경별)
├── provider.tf                ← provider 설정 (환경별)
├── variables.tf
├── main.tf                    ← VM 리소스 (환경별)
├── outputs.tf
├── cloud-init.yaml            ← 🅰 user-data 템플릿 (🅲도 선택 사용)
├── terraform.tfvars           ← 내 환경 값 (gitignore)
└── terraform.tfvars.example   ← 값 없이 키만 적어둔 예시 (커밋)
```

## 필요한 것
- 루트 README의 **0단계 + 내 환경(🅰/🅱/🅲) 준비** 완료
- SSH 키 `~/.ssh/tfa_lab`

## 정리
```bash
terraform destroy
```
🅲 AWS는 **실습이 끝나면 바로** destroy 한다.

---

## 0. 시작 전에

### cloud-init이란?
클라우드 이미지(Ubuntu cloud image, AMI)는 "처음 부팅할 때 설정을 받아서 적용"하도록 만들어져 있다. 그 설정을 전달하는 표준이 **cloud-init**이다.
```
Terraform ──(user-data: 사용자, SSH 키, 호스트 이름, 패키지)──▶ VM 첫 부팅 시 cloud-init이 적용
```
- 🅰 노트북: user-data를 ISO로 만들어 CD-ROM처럼 꽂는다 (`libvirt_cloudinit_disk`)
- 🅱 Proxmox: Proxmox가 cloud-init 드라이브를 만들어준다 (`initialization` 블록)
- 🅲 AWS: EC2 메타데이터 서비스로 전달한다 (`key_name`, `user_data`)

> 💡 cloud-init은 **첫 부팅 때 딱 한 번** 동작한다. 그 뒤의 서버 설정은 Ansible의 몫이다 (04단계~).

### 현재 상태 확인
```bash
cd ~/program/hello_tf_ansible/02_terraform-vm
ls ~/.ssh/tfa_lab.pub
```
- 🅰 `virsh -c qemu:///system list --all`
- 🅱 `curl -sk -H "Authorization: PVEAPIToken=$PVE_TOKEN" https://<pve-host>:8006/api2/json/version`
- 🅲 `aws sts get-caller-identity --profile tfa`

---

## Step 1. 공통 변수의 뼈대

어느 환경이든 VM에는 이름, CPU, 메모리, SSH 키가 필요하다. Step 3에서 환경별 변수를 더 붙인다.

📄 `variables.tf` (공통 부분)
```hcl
variable "vm_name" {
  type    = string
  default = "tfa-vm1"
}

variable "cpu" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type    = number
  default = 2048
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/tfa_lab.pub"
}
```

---

## Step 2. Provider 설정 (환경별)

### 🅰 노트북 (libvirt)

📄 `versions.tf`
```hcl
terraform {
  required_version = ">= 1.10"
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.8.3"     # ⚠️ 0.9부터 스키마가 완전히 바뀜. 0.8로 고정
    }
  }
}
```

📄 `provider.tf`
```hcl
provider "libvirt" {
  uri = "qemu:///system"
}
```

### 🅱 사내 Proxmox (bpg/proxmox)

📄 `versions.tf`
```hcl
terraform {
  required_version = ">= 1.10"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.80"      # init 후 .terraform.lock.hcl에서 실제 버전 확인
    }
  }
}
```

📄 `provider.tf`
```hcl
provider "proxmox" {
  endpoint  = var.pve_endpoint    # https://<pve-host>:8006/
  api_token = var.pve_api_token   # tfa@pve!terraform=<UUID>
  insecure  = true                # 사내 자체 서명 인증서일 때만
}
```

> 💡 토큰을 tfvars에 두기 싫으면 환경 변수 `PROXMOX_VE_API_TOKEN`을 쓸 수 있다. 이때는 `api_token` 줄을 지운다.

### 🅲 AWS

📄 `versions.tf`
```hcl
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
```

📄 `provider.tf`
```hcl
provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile

  default_tags {
    tags = {
      Project   = "hello_tf_ansible"
      ManagedBy = "terraform"
    }
  }
}
```
> 💡 `default_tags`를 걸어두면 이 provider로 만드는 **모든 리소스**에 태그가 붙는다. 나중에 남은 리소스를 찾을 때 쓴다.

### init
```bash
terraform init
cat .terraform.lock.hcl
```

---

## Step 3. 환경별 변수 + tfvars

### 🅰 노트북
📄 `variables.tf`에 추가
```hcl
variable "base_image" {
  description = "Ubuntu cloud image 경로 또는 URL"
  type        = string
  default     = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "disk_size_gb" {
  type    = number
  default = 10
}
```
📄 `terraform.tfvars`
```hcl
# 0단계에서 미리 받아뒀다면 (Terraform은 ~를 해석 못 하니 절대 경로로)
base_image = "/home/<내계정>/images/noble-server-cloudimg-amd64.img"
```

### 🅱 사내 Proxmox
📄 `variables.tf`에 추가
```hcl
variable "pve_endpoint" { type = string }

variable "pve_api_token" {
  type      = string
  sensitive = true          # plan/apply 출력에 값이 안 보이게
}

variable "pve_node" { type = string }                         # 예: pve01
variable "pve_vm_id" { type = number }                        # 예: 9101 (받은 범위 안에서)
variable "pve_pool" { type = string }                         # 예: tfa-lab
variable "pve_datastore" { type = string }                    # 디스크용 예: local-lvm
variable "pve_image_datastore" { type = string }              # 이미지용 예: local
variable "pve_bridge" { type = string }                       # 예: vmbr0

variable "pve_vlan_id" {
  type    = number
  default = null            # VLAN이 없으면 null
}

variable "ip_cidr" { type = string }                          # 예: 10.10.0.101/24
variable "gateway" { type = string }                          # 예: 10.10.0.1
variable "dns_servers" { type = list(string) }
```
📄 `terraform.tfvars`
```hcl
pve_endpoint        = "https://pve.example.internal:8006/"
pve_api_token       = "tfa@pve!terraform=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
pve_node            = "pve01"
pve_vm_id           = 9101
pve_pool            = "tfa-lab"
pve_datastore       = "local-lvm"
pve_image_datastore = "local"
pve_bridge          = "vmbr0"
ip_cidr             = "10.10.0.101/24"
gateway             = "10.10.0.1"
dns_servers         = ["10.10.0.1"]
```

### 🅲 AWS
📄 `variables.tf`에 추가
```hcl
variable "aws_region" {
  type    = string
  default = "ap-northeast-2"
}

variable "aws_profile" {
  type    = string
  default = "tfa"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "my_ip_cidr" {
  description = "SSH를 허용할 내 공인 IP (예: 203.0.113.10/32)"
  type        = string
}
```
📄 `terraform.tfvars`
```hcl
my_ip_cidr = "203.0.113.10/32"   # curl -s https://checkip.amazonaws.com 결과 + /32
```
> 🅲은 `cpu`, `memory_mb` 변수를 안 쓴다. 인스턴스 타입이 CPU/메모리를 정한다.

### tfvars.example
`terraform.tfvars`는 gitignore 대상이다. 다른 사람(미래의 나)을 위해 **값을 지운 예시**를 커밋한다.
```bash
sed -E 's/=.*/= ""/' terraform.tfvars > terraform.tfvars.example
```

---

## Step 4. VM 리소스 (환경별)

### 🅰 노트북 (libvirt)

📄 `cloud-init.yaml`
```yaml
#cloud-config
hostname: ${hostname}
users:
  - name: ubuntu
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys:
      - ${ssh_public_key}
package_update: true
packages:
  - qemu-guest-agent
runcmd:
  - systemctl enable --now qemu-guest-agent
```
> `${...}`는 YAML이 아니라 Terraform `templatefile` 함수가 채울 자리다.

📄 `main.tf`
```hcl
# 1) 베이스 이미지 (읽기 전용 원본처럼 사용)
resource "libvirt_volume" "base" {
  name   = "tfa-ubuntu-noble-base.qcow2"
  pool   = "default"
  source = var.base_image
  format = "qcow2"
}

# 2) VM 디스크: 베이스 이미지를 복제(backing file)해서 만든다
resource "libvirt_volume" "root" {
  name           = "${var.vm_name}-root.qcow2"
  pool           = "default"
  base_volume_id = libvirt_volume.base.id
  size           = var.disk_size_gb * 1024 * 1024 * 1024
  format         = "qcow2"
}

# 3) cloud-init ISO
resource "libvirt_cloudinit_disk" "init" {
  name = "${var.vm_name}-init.iso"
  pool = "default"
  user_data = templatefile("${path.module}/cloud-init.yaml", {
    hostname       = var.vm_name
    ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
  })
}

# 4) VM
resource "libvirt_domain" "vm" {
  name      = var.vm_name
  vcpu      = var.cpu
  memory    = var.memory_mb
  cloudinit = libvirt_cloudinit_disk.init.id

  cpu {
    mode = "host-passthrough"
  }

  network_interface {
    network_name   = "default"
    wait_for_lease = true      # DHCP로 IP를 받을 때까지 apply가 기다린다
  }

  disk {
    volume_id = libvirt_volume.root.id
  }

  console {
    type        = "pty"
    target_type = "serial"
    target_port = "0"
  }
}
```

**왜 볼륨이 2개?** 베이스 이미지 하나를 여러 VM이 공유하고, VM마다 **바뀐 부분만** 따로 저장한다 (qcow2 backing file). 03단계에서 VM을 3대 만들어도 이미지는 한 번만 받는다.

### 🅱 사내 Proxmox (bpg/proxmox)

📄 `main.tf`
```hcl
# 1) Ubuntu cloud image를 Proxmox 스토리지로 내려받기
resource "proxmox_virtual_environment_download_file" "ubuntu" {
  content_type = "iso"                                 # .img 이미지는 iso 타입으로 받는다
  datastore_id = var.pve_image_datastore
  node_name    = var.pve_node
  url          = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
  file_name    = "tfa-noble-server-cloudimg-amd64.img"
}

# 2) VM
resource "proxmox_virtual_environment_vm" "vm" {
  name      = var.vm_name
  node_name = var.pve_node
  vm_id     = var.pve_vm_id
  pool_id   = var.pve_pool
  tags      = ["tfa", "terraform"]

  agent {
    enabled = false          # Ubuntu cloud image에는 qemu-guest-agent가 없다. true면 apply가 기다리다 타임아웃
  }

  cpu {
    cores = var.cpu
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = var.memory_mb
  }

  disk {
    datastore_id = var.pve_datastore
    file_id      = proxmox_virtual_environment_download_file.ubuntu.id
    interface    = "virtio0"
    size         = 10
  }

  network_device {
    bridge  = var.pve_bridge
    vlan_id = var.pve_vlan_id
  }

  operating_system {
    type = "l26"             # Linux 2.6+ 커널
  }

  serial_device {}           # Ubuntu cloud image는 시리얼 콘솔이 있어야 콘솔 화면이 보인다

  # cloud-init 드라이브
  initialization {
    datastore_id = var.pve_datastore

    ip_config {
      ipv4 {
        address = var.ip_cidr
        gateway = var.gateway
      }
    }

    dns {
      servers = var.dns_servers
    }

    user_account {
      username = "ubuntu"
      keys     = [trimspace(file(pathexpand(var.ssh_public_key_path)))]
    }
  }
}
```

> 💡 **템플릿 복제 방식**: 회사에 이미 만들어둔 VM 템플릿이 있다면 `disk.file_id` 대신 `clone { vm_id = <템플릿ID> }` 블록으로 복제할 수도 있다. 이번 실습은 "이미지부터 전부 코드로" 해본다.

### 🅲 AWS

📄 `main.tf`
```hcl
# --- 네트워크 ---
resource "aws_vpc" "lab" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_hostnames = true
  tags                 = { Name = "tfa-vpc" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "tfa-igw" }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = "10.20.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true            # 인스턴스에 공인 IP 자동 할당
  tags                    = { Name = "tfa-public" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab.id
  }
  tags = { Name = "tfa-public-rt" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# --- 방화벽 ---
resource "aws_security_group" "ssh" {
  name   = "tfa-ssh"
  vpc_id = aws_vpc.lab.id

  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- SSH 키 ---
resource "aws_key_pair" "lab" {
  key_name   = "tfa-lab"
  public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# --- AMI 찾기 (data source: 만드는 게 아니라 "조회"만 한다) ---
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]   # Canonical 공식 계정
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

# --- EC2 ---
resource "aws_instance" "vm" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.ssh.id]
  key_name               = aws_key_pair.lab.key_name

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
  }

  tags = { Name = var.vm_name }
}
```

**AWS는 왜 이렇게 길까?** 노트북/Proxmox에는 이미 네트워크(브리지, NAT)가 있지만, AWS는 **네트워크부터 직접** 만든다. VPC → 서브넷 → 인터넷 게이트웨이 → 라우팅 → 보안 그룹. 하나라도 빠지면 SSH가 안 된다 (Step 8에서 직접 빼본다).

> 💡 AMI는 계속 새로 나온다. `most_recent = true`면 몇 주 뒤 `plan`에서 AMI가 바뀌어 **인스턴스 재생성**이 뜰 수 있다. 실무에서는 AMI ID를 고정하거나 `lifecycle { ignore_changes = [ami] }`를 쓴다.

---

## Step 5. Output + apply + 접속

📄 `outputs.tf` (내 환경 것만)
```hcl
# 🅰 노트북
output "ip" {
  value = libvirt_domain.vm.network_interface[0].addresses[0]
}

# 🅱 Proxmox
output "ip" {
  value = split("/", var.ip_cidr)[0]
}

# 🅲 AWS
output "ip" {
  value = aws_instance.vm.public_ip
}
```

```bash
terraform fmt && terraform validate
terraform plan
terraform apply
terraform output -raw ip
```

### 접속
```bash
IP=$(terraform output -raw ip)
ssh -i ~/.ssh/tfa_lab ubuntu@$IP
```
VM 안에서:
```bash
cloud-init status --wait       # status: done 이 나올 때까지 기다림
hostname                       # tfa-vm1
df -h /                        # 10G 근처 (이미지 원본은 3.5G 정도인데 자동으로 늘어남)
nproc; free -h
exit
```

> 💡 매번 `-i`를 치기 귀찮으면 `~/.ssh/config`에 추가하자.
> ```
> Host 192.168.122.* 10.10.0.* *.compute.amazonaws.com
>   User ubuntu
>   IdentityFile ~/.ssh/tfa_lab
>   StrictHostKeyChecking accept-new
> ```

### state 보기
```bash
terraform state list
terraform state show <VM 리소스 주소>    # 예: libvirt_domain.vm / proxmox_virtual_environment_vm.vm / aws_instance.vm
```

---

## Step 6. 바꾸면 어떻게 되나: `~` vs `-/+` ⭐

### 6-1. 스펙 변경
- 🅰 🅱 `memory_mb = 1024`로 바꾸고 `terraform plan`
- 🅲 `instance_type = "t3.small"`로 바꾸고 `terraform plan`

✅ 예상 결과: `~ update in-place`. 디스크(데이터)는 그대로 두고 설정만 바뀐다. (VM이 재부팅될 수는 있다)
```bash
terraform apply
ssh -i ~/.ssh/tfa_lab ubuntu@$IP free -h
```

### 6-2. 재생성되는 변경
- 🅰 `vm_name = "tfa-vm2"` 로 바꾸고 plan
- 🅱 `pve_vm_id`를 다른 번호로 바꾸고 plan
- 🅲 `root_block_device.volume_size`는 늘리기만 가능(제자리), 대신 `availability_zone`을 `c`로 바꿔서 plan

✅ 예상 결과: `-/+ ... must be replaced`, 어떤 속성 옆에 `# forces replacement`가 붙는지 찾아본다.
> ⚠️ 재생성 = 디스크까지 새로 만든다. VM 안에 만들어둔 파일은 사라진다. **plan에서 `-/+`를 보면 일단 멈추고 생각하자.**

확인만 하고 apply 하지 않는다. 값을 원래대로 돌린다.

---

## Step 7. 드리프트 감지

Terraform 밖에서 손으로 바꿔본다.
- 🅰 `virsh -c qemu:///system setmaxmem tfa-vm1 3G --config` (또는 virt-manager에서 메모리 변경)
- 🅱 Proxmox UI에서 tfa-vm1의 메모리 변경, 또는 태그 추가
- 🅲 AWS 콘솔에서 EC2에 태그 `Owner=manual` 추가

```bash
terraform plan -refresh-only
```
✅ 예상 결과: `Terraform detected the following changes made outside of Terraform`
→ 그 다음 선택지는 두 가지다.
1. **코드가 맞다**: `terraform apply` → 수동 변경을 되돌린다
2. **수동 변경이 맞다**: 코드를 수정해서 실제와 맞춘다 (또는 `terraform apply -refresh-only`로 state만 갱신)

여기서는 1번으로 되돌린다.

---

## Step 8. 일부러 망가뜨리기 💥

하나씩 해보고 **에러 메시지를 읽은 뒤** 원복한다.
- [ ] `ssh_public_key_path`를 없는 파일로 → plan에서 `file()` 에러
- [ ] 🅰 `network_name = "nope"` → 없는 네트워크
- [ ] 🅱 토큰 마지막 글자를 틀리게 → 401, VMID를 남의 VM 번호로 → 이미 존재 에러 (⚠️ 꼭 **존재하는지 확인만**, 실제 남의 ID로 apply하지 말 것. plan에서는 안 잡히고 apply에서 실패하는 것도 확인 포인트)
- [ ] 🅲 `aws_route_table_association` 블록을 주석 처리하고 apply → 인스턴스는 뜨는데 **SSH 타임아웃**. 왜일까? (인터넷 게이트웨이로 가는 경로가 없다)
- [ ] 🅲 `my_ip_cidr`를 엉뚱한 IP로 → SSH 타임아웃 (보안 그룹)

---

## Step 9. 정리

```bash
terraform destroy
```
남은 게 없는지 확인
- 🅰 `virsh -c qemu:///system list --all | grep tfa-; virsh -c qemu:///system vol-list default | grep tfa-`
- 🅱 Proxmox UI의 Pool `tfa-lab`, 이미지 스토리지의 ISO Images 목록 (다운로드한 이미지도 지워진다)
- 🅲 EC2 콘솔, VPC 콘솔 (루트 README의 태그 검색 명령)

```bash
ssh-keygen -R $IP     # 다음에 같은 IP로 새 VM이 생기면 호스트 키 경고가 뜨므로
```

---

## ✅ 정리하며 확인할 것
- [ ] 내 환경에서 VM 하나를 만드는 데 필요한 리소스를 그림으로 그릴 수 있다
- [ ] cloud-init이 무엇을 언제 하는지 안다
- [ ] plan에서 `-/+`를 보면 왜 멈춰야 하는지 안다
- [ ] 드리프트를 감지하고, 되돌릴지 코드에 반영할지 고를 수 있다

👉 다음: [03_terraform-multi-vm](../03_terraform-multi-vm/README.md)
