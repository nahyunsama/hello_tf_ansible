# 03_terraform-multi-vm: VM 여러 대 + 모듈 + 인벤토리 생성

02에서 VM 1대를 만들었다. 이번엔 **역할이 있는 VM 3대**(`lb1`, `web1`, `web2`)를 만들고, VM 코드를 **모듈**로 묶고, Ansible이 바로 쓸 수 있는 **인벤토리 파일을 Terraform이 자동으로 만들게** 한다.

> 🖥️ 공유 리소스(이미지, 네트워크)와 모듈 내부는 환경별로 다르고, `for_each`, 모듈 호출, 인벤토리 생성은 **모든 환경이 같다.**

> 02의 코드를 출발점으로 쓴다. 복사해 와서 **바뀌는 부분만** 고치면서 진행한다.
> 목표는 "VM 목록(tfvars)만 고치면 VM과 인벤토리가 같이 바뀌는" 구조다.

## 만들 구조
```
terraform.tfvars                         Terraform                          결과
┌────────────────────┐      ┌───────────────────────────────┐
│ vms = {            │      │ 공유 리소스 (이미지/네트워크)     │
│   lb1  = {lb}      │─────▶│ module "vm" (for_each = vms)  │──▶  tfa-lb1, tfa-web1, tfa-web2
│   web1 = {web}     │      │   └ modules/vm/  (VM 1대 정의) │
│   web2 = {web}     │      │ local_file "inventory"        │──▶  generated/hosts.ini
│ }                  │      └───────────────────────────────┘          │
└────────────────────┘                                                 ▼
                                                              04, 05 Ansible이 사용
```

`generated/hosts.ini` 예시
```ini
[lb]
lb1 ansible_host=192.168.122.11 private_ip=192.168.122.11

[web]
web1 ansible_host=192.168.122.12 private_ip=192.168.122.12
web2 ansible_host=192.168.122.13 private_ip=192.168.122.13
```

## 학습 키워드
map(object) 변수 · `optional()` · for_each · locals · Module (input/output) · `moved` 블록 · `templatefile` · `%{ for }` 템플릿 문법 · 원격 state (S3 + `use_lockfile`)

## 체크리스트
- [ ] map(object) 변수로 VM 목록 정의 (`role`, `cpu`, `memory_mb` ...)
- [ ] VM 1대 코드를 `modules/vm`으로 분리, 루트에서 `for_each`로 3번 호출
- [ ] `templatefile`로 역할(role)별 그룹이 있는 Ansible 인벤토리 생성
- [ ] `ssh` 3대 모두 접속 확인
- [ ] `web3` 추가 → 인벤토리에 자동 반영, `web3` 삭제 → 다른 VM은 그대로인지 확인
- [ ] 모듈 이름을 바꾸면 전부 재생성되는 것을 plan으로 확인 → `moved` 블록으로 해결
- [ ] (🅲 AWS) S3 backend + `use_lockfile`로 원격 state, 두 터미널 동시 apply → 락 확인
- [ ] (🅰 🅱) 원격 state는 개념만: 팀에서 왜 필요한지, 사내 GitLab HTTP backend 같은 선택지

## 최종 파일 구조
```
03_terraform-multi-vm/
├── README.md
├── versions.tf
├── provider.tf
├── variables.tf
├── terraform.tfvars          ← VM 목록 + 환경 값 (gitignore)
├── shared.tf                 ← 🅰 베이스 이미지 / 🅱 이미지 다운로드 / 🅲 VPC·SG·키·AMI
├── main.tf                   ← module "vm" 호출 (for_each)
├── inventory.tf              ← 인벤토리 생성
├── inventory.tftpl           ← 인벤토리 템플릿
├── outputs.tf
├── modules/
│   └── vm/
│       ├── variables.tf
│       ├── main.tf           ← VM 1대 (환경별)
│       ├── outputs.tf
│       └── cloud-init.yaml   ← 🅰만
└── generated/
    └── hosts.ini             ← apply하면 생김 (gitignore)
```

## ⚠️ 이 VM들은 04, 05에서 계속 쓴다
- 🅰 🅱: 실습이 끝나도 destroy 하지 않고 둔다. (🅰 노트북을 껐다 켜면 `virsh -c qemu:///system start tfa-<name>`)
- 🅲 AWS: **그날 끝나면 destroy**, 다음 날 `terraform apply` 한 번이면 다시 생긴다. 공인 IP가 바뀌어도 인벤토리가 자동으로 다시 만들어진다.
- 06단계로 넘어갈 때 이 폴더에서 `terraform destroy` 한다.

---

## 0. 시작 전에

### 모듈이란?
**함수**라고 생각하면 된다.
```
module "vm"  ──입력(variables)──▶  modules/vm/ (VM 1대 만드는 코드)  ──출력(outputs)──▶  ip, private_ip
```
- 루트 모듈: 지금 `terraform apply`를 실행하는 폴더
- 자식 모듈: `source = "./modules/vm"`으로 부르는 폴더. 자식은 루트의 변수를 **볼 수 없다.** 필요한 건 전부 입력으로 넘겨야 한다.
- 모듈 호출에도 `for_each`를 쓸 수 있다 → 같은 모듈을 3번 부른다.

### 02 정리 확인
```bash
cd ~/program/hello_tf_ansible/02_terraform-vm && terraform state list   # 비어 있어야 함
cd ~/program/hello_tf_ansible/03_terraform-multi-vm
```

---

## Step 1. 버전, provider, VM 목록 변수

```bash
cp ../02_terraform-vm/{versions.tf,provider.tf} .
```

📄 `variables.tf`
```hcl
variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/tfa_lab.pub"
}

variable "vms" {
  description = "만들 VM 목록. 키가 VM 이름(접두사 tfa- 제외)이 된다"
  type = map(object({
    role          = string                        # 인벤토리 그룹 이름 (lb, web ...)
    cpu           = optional(number, 1)
    memory_mb     = optional(number, 1024)
    vm_id         = optional(number)              # 🅱 Proxmox VMID
    ip_cidr       = optional(string)              # 🅱 Proxmox 고정 IP (예: 10.10.0.101/24)
    instance_type = optional(string, "t3.micro")  # 🅲 AWS
  }))
}
```

**`optional(타입, 기본값)`**: object 안의 속성을 생략할 수 있게 한다. 환경마다 필요한 속성이 달라도 변수 하나로 처리할 수 있다.

02의 환경별 변수도 가져온다 (VM 이름/CPU/메모리 관련만 빼고).
- 🅰 `base_image`, `disk_size_gb`
- 🅱 `pve_endpoint`, `pve_api_token`, `pve_node`, `pve_pool`, `pve_datastore`, `pve_image_datastore`, `pve_bridge`, `pve_vlan_id`, `gateway`, `dns_servers` (`pve_vm_id`, `ip_cidr`는 이제 VM마다 다르므로 빼고 `vms` 안으로)
- 🅲 `aws_region`, `aws_profile`, `my_ip_cidr`

📄 `terraform.tfvars` (VM 목록 부분, 환경별 값은 02의 것을 복사)
```hcl
# 🅰 노트북 / 🅲 AWS
vms = {
  lb1  = { role = "lb" }
  web1 = { role = "web" }
  web2 = { role = "web" }
}

# 🅱 Proxmox: VMID와 IP를 VM마다 지정
vms = {
  lb1  = { role = "lb",  vm_id = 9111, ip_cidr = "10.10.0.111/24" }
  web1 = { role = "web", vm_id = 9112, ip_cidr = "10.10.0.112/24" }
  web2 = { role = "web", vm_id = 9113, ip_cidr = "10.10.0.113/24" }
}
```
> 내 환경 것 하나만 남긴다.

---

## Step 2. VM 1대 모듈 만들기 (환경별)

공통 입력/출력부터.

📄 `modules/vm/variables.tf` (공통 부분)
```hcl
variable "name" { type = string }
variable "cpu" { type = number }
variable "memory_mb" { type = number }
variable "ssh_public_key" { type = string }   # 파일 경로가 아니라 키 내용
```

📄 `modules/vm/outputs.tf`
```hcl
output "ip" {
  description = "노트북에서 SSH로 접속할 IP"
  value       = local.ip
}

output "private_ip" {
  description = "VM끼리 통신할 때 쓰는 IP (🅲에서만 ip와 다름)"
  value       = local.private_ip
}
```
> 환경마다 IP를 꺼내는 방법이 다르니, `main.tf`에서 `local.ip`, `local.private_ip`를 정의한다.

### 🅰 노트북

```bash
cp ../02_terraform-vm/cloud-init.yaml modules/vm/
```

📄 `modules/vm/variables.tf`에 추가
```hcl
variable "base_volume_id" { type = string }
variable "disk_size_gb" { type = number }
```

📄 `modules/vm/main.tf`
```hcl
resource "libvirt_volume" "root" {
  name           = "${var.name}-root.qcow2"
  pool           = "default"
  base_volume_id = var.base_volume_id
  size           = var.disk_size_gb * 1024 * 1024 * 1024
  format         = "qcow2"
}

resource "libvirt_cloudinit_disk" "init" {
  name = "${var.name}-init.iso"
  pool = "default"
  user_data = templatefile("${path.module}/cloud-init.yaml", {
    hostname       = var.name
    ssh_public_key = var.ssh_public_key
  })
}

resource "libvirt_domain" "this" {
  name      = var.name
  vcpu      = var.cpu
  memory    = var.memory_mb
  cloudinit = libvirt_cloudinit_disk.init.id

  cpu {
    mode = "host-passthrough"
  }

  network_interface {
    network_name   = "default"
    wait_for_lease = true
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

locals {
  ip         = libvirt_domain.this.network_interface[0].addresses[0]
  private_ip = local.ip
}
```
> 💡 모듈 안에서 `path.module`은 **모듈 폴더**(`modules/vm`)를 가리킨다. 그래서 `cloud-init.yaml`을 모듈 폴더로 옮겼다.

### 🅱 사내 Proxmox

📄 `modules/vm/variables.tf`에 추가
```hcl
variable "node_name" { type = string }
variable "vm_id" { type = number }
variable "pool_id" { type = string }
variable "datastore_id" { type = string }
variable "image_file_id" { type = string }
variable "bridge" { type = string }
variable "vlan_id" {
  type    = number
  default = null
}
variable "ip_cidr" { type = string }
variable "gateway" { type = string }
variable "dns_servers" { type = list(string) }
```

📄 `modules/vm/main.tf`
```hcl
resource "proxmox_virtual_environment_vm" "this" {
  name      = var.name
  node_name = var.node_name
  vm_id     = var.vm_id
  pool_id   = var.pool_id
  tags      = ["tfa", "terraform"]

  agent { enabled = false }

  cpu {
    cores = var.cpu
    type  = "x86-64-v2-AES"
  }

  memory { dedicated = var.memory_mb }

  disk {
    datastore_id = var.datastore_id
    file_id      = var.image_file_id
    interface    = "virtio0"
    size         = 10
  }

  network_device {
    bridge  = var.bridge
    vlan_id = var.vlan_id
  }

  operating_system { type = "l26" }
  serial_device {}

  initialization {
    datastore_id = var.datastore_id
    ip_config {
      ipv4 {
        address = var.ip_cidr
        gateway = var.gateway
      }
    }
    dns { servers = var.dns_servers }
    user_account {
      username = "ubuntu"
      keys     = [var.ssh_public_key]
    }
  }
}

locals {
  ip         = split("/", var.ip_cidr)[0]
  private_ip = local.ip
}
```

> ⚠️ 자식 모듈도 provider가 필요하다. `bpg/proxmox`처럼 `hashicorp/` 소속이 아닌 provider는 **모듈에도 `required_providers`**를 적어줘야 한다. 🅰 libvirt도 마찬가지.
> 📄 `modules/vm/versions.tf`
> ```hcl
> terraform {
>   required_providers {
>     proxmox = { source = "bpg/proxmox" }      # 🅰는 libvirt = { source = "dmacvicar/libvirt" }
>   }
> }
> ```

### 🅲 AWS

📄 `modules/vm/variables.tf`에 추가
```hcl
variable "ami_id" { type = string }
variable "instance_type" { type = string }
variable "subnet_id" { type = string }
variable "security_group_ids" { type = list(string) }
variable "key_name" { type = string }
```

📄 `modules/vm/main.tf`
```hcl
resource "aws_instance" "this" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = var.security_group_ids
  key_name               = var.key_name

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
  }

  tags = { Name = var.name }
}

locals {
  ip         = aws_instance.this.public_ip
  private_ip = aws_instance.this.private_ip
}
```
> 🅲에서는 `ssh_public_key` 입력을 안 쓴다 (키 페어는 루트의 공유 리소스). 공통 변수에서 지워도 되고, 그냥 둬도 된다.

---

## Step 3. 공유 리소스 + 모듈 호출

**VM마다 만들면 안 되는 것**(이미지, 네트워크)은 루트에 한 번만 만들고, 그 ID를 모듈에 넘긴다.

📄 `shared.tf`
- 🅰 02의 `libvirt_volume.base` 블록을 그대로 옮긴다
- 🅱 02의 `proxmox_virtual_environment_download_file.ubuntu` 블록을 그대로 옮긴다
- 🅲 02의 VPC, IGW, 서브넷, 라우팅, 보안 그룹, 키 페어, `data.aws_ami` 를 그대로 옮기고, 보안 그룹에 **HTTP(80)**를 추가한다 (05에서 웹 페이지 확인용)
  ```hcl
  ingress {
    description = "HTTP from my IP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }
  ```

공통 locals도 여기에 둔다.
```hcl
locals {
  ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}
```

📄 `main.tf`
```hcl
module "vm" {
  source   = "./modules/vm"
  for_each = var.vms

  name           = "tfa-${each.key}"
  cpu            = each.value.cpu
  memory_mb      = each.value.memory_mb
  ssh_public_key = local.ssh_public_key

  # 🅰 노트북
  base_volume_id = libvirt_volume.base.id
  disk_size_gb   = var.disk_size_gb

  # 🅱 Proxmox
  node_name     = var.pve_node
  vm_id         = each.value.vm_id
  pool_id       = var.pve_pool
  datastore_id  = var.pve_datastore
  image_file_id = proxmox_virtual_environment_download_file.ubuntu.id
  bridge        = var.pve_bridge
  vlan_id       = var.pve_vlan_id
  ip_cidr       = each.value.ip_cidr
  gateway       = var.gateway
  dns_servers   = var.dns_servers

  # 🅲 AWS
  ami_id             = data.aws_ami.ubuntu.id
  instance_type      = each.value.instance_type
  subnet_id          = aws_subnet.public.id
  security_group_ids = [aws_security_group.ssh.id]
  key_name           = aws_key_pair.lab.key_name
}
```
> 내 환경 줄만 남긴다.

📄 `outputs.tf`
```hcl
output "vms" {
  value = { for name, m in module.vm : name => m.ip }
}
```

### init & apply
```bash
terraform init        # 모듈이 추가되면 init을 다시 해야 한다
terraform fmt -recursive && terraform validate
terraform plan
terraform apply
terraform output vms
terraform state list
```
✅ 예상 결과: 주소가 `module.vm["web1"].libvirt_domain.this`처럼 **모듈 키 + 내부 리소스**로 붙는다.

```bash
for ip in $(terraform output -json vms | jq -r '.[]'); do
  ssh -i ~/.ssh/tfa_lab -o StrictHostKeyChecking=accept-new ubuntu@$ip hostname
done
```

---

## Step 4. Ansible 인벤토리 자동 생성 ⭐

### 4-1. 역할별로 묶기
📄 `inventory.tf`
```hcl
locals {
  roles = distinct([for vm in var.vms : vm.role])

  # { lb = { lb1 = {...} }, web = { web1 = {...}, web2 = {...} } }
  hosts_by_role = {
    for role in local.roles : role => {
      for name, vm in var.vms : name => {
        ip         = module.vm[name].ip
        private_ip = module.vm[name].private_ip
      } if vm.role == role
    }
  }
}

resource "local_file" "inventory" {
  filename        = "${path.module}/generated/hosts.ini"
  file_permission = "0644"
  content = templatefile("${path.module}/inventory.tftpl", {
    hosts_by_role = local.hosts_by_role
  })
}
```

### 4-2. 템플릿
📄 `inventory.tftpl`
```
%{ for role, hosts in hosts_by_role ~}
[${role}]
%{ for name, h in hosts ~}
${name} ansible_host=${h.ip} private_ip=${h.private_ip}
%{ endfor ~}

%{ endfor ~}
[all:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=~/.ssh/tfa_lab
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new'
```
- `%{ for ... }` / `%{ endfor }`: 템플릿 반복문
- `~`: 앞뒤 줄바꿈 제거. 빼고 실행해 보면 빈 줄이 잔뜩 생기는 걸 볼 수 있다.

> ⚠️ 그룹 이름에 `-`를 쓰면 Ansible이 경고를 낸다. 역할 이름은 `lb`, `web`, `k3s_server`처럼 **밑줄**로 짓는다.

### 4-3. 적용 & 확인
```bash
terraform init        # local provider가 새로 필요
terraform apply
cat generated/hosts.ini
ansible-inventory -i generated/hosts.ini --graph
```
✅ 예상 결과
```
@all:
  |--@ungrouped:
  |--@lb:
  |  |--lb1
  |--@web:
  |  |--web1
  |  |--web2
```
> 💡 `ansible`이 바로 되는지도 맛보기로: `ansible -i generated/hosts.ini all -m ping` (04단계 주제)

---

## Step 5. VM 추가 / 삭제

📄 `terraform.tfvars`의 `vms`에 추가 (🅱는 `vm_id`, `ip_cidr`도)
```hcl
  web3 = { role = "web" }
```
```bash
terraform plan
```
✅ 예상 결과: `module.vm["web3"]` 관련 리소스 생성 + `local_file.inventory` 재생성. **lb1, web1, web2는 그대로.**
```bash
terraform apply
cat generated/hosts.ini     # web3가 추가됨
```

이제 `web3`를 지우고 apply → web3만 삭제되고 인벤토리에서도 빠진다.
> 💡 01에서 배운 for_each의 장점이 VM에서 그대로 나타난다. count였다면 어땠을까?

---

## Step 6. 리팩터링: `moved` 블록 ⭐

모듈 이름 `vm`을 더 의미 있는 `node`로 바꾸고 싶어졌다.

📄 `main.tf`: `module "vm"` → `module "node"`
📄 `inventory.tf`, `outputs.tf`: `module.vm` → `module.node`

```bash
terraform init
terraform plan
```
✅ 예상 결과: `Plan: N to add, 0 to change, N to destroy.` 😱
→ Terraform 입장에서는 `module.vm`이 사라지고 `module.node`가 새로 생긴 것이다. **이름만 바꿨는데 VM 3대가 전부 재생성된다.**

📄 `main.tf`에 추가
```hcl
moved {
  from = module.vm
  to   = module.node
}
```
```bash
terraform plan
```
✅ 예상 결과
```
  # module.vm["lb1"].libvirt_domain.this has moved to module.node["lb1"].libvirt_domain.this
  ...
Plan: 0 to add, 0 to change, 0 to destroy.
```
```bash
terraform apply
terraform state list
```
> 💡 `moved` 블록은 "state 안의 주소만 바꿔라"라는 뜻이다. 예전에는 `terraform state mv` 명령으로 했지만, 코드로 남기면 리뷰도 되고 다른 사람 환경에도 똑같이 적용된다. apply한 뒤에도 한동안 남겨두는 것이 관례다.

---

## Step 7. 원격 State

### 왜 필요한가?
- `terraform.tfstate`가 내 노트북에만 있으면, 다른 사람(또는 CI)이 같은 인프라를 다룰 수 없다.
- 두 사람이 동시에 apply 하면 state가 꼬인다 → **락(lock)**이 필요하다.

### 🅲 AWS: S3 backend
버킷은 Terraform 밖에서 한 번만 만든다 (state를 저장할 곳을 state로 관리하는 닭과 달걀 문제).
```bash
BUCKET=tfa-state-$(openssl rand -hex 4)
aws s3api create-bucket --bucket $BUCKET --profile tfa --region ap-northeast-2 \
  --create-bucket-configuration LocationConstraint=ap-northeast-2
aws s3api put-bucket-versioning --bucket $BUCKET --profile tfa \
  --versioning-configuration Status=Enabled
echo $BUCKET
```

📄 `backend.tf`
```hcl
terraform {
  backend "s3" {
    bucket       = "tfa-state-xxxxxxxx"     # 위에서 만든 이름
    key          = "03_terraform-multi-vm/terraform.tfstate"
    region       = "ap-northeast-2"
    profile      = "tfa"
    encrypt      = true
    use_lockfile = true                     # S3 자체 락 (예전엔 DynamoDB가 필요했음)
  }
}
```
```bash
terraform init -migrate-state      # 로컬 state를 S3로 옮길지 묻는다 → yes
ls terraform.tfstate*              # 로컬 파일은 비어 있거나 백업만 남음
aws s3 ls s3://$BUCKET/03_terraform-multi-vm/ --profile tfa
```

**락 확인**: 터미널 두 개에서 동시에
```bash
terraform apply       # 터미널 1: yes 치기 전에 멈춰 둔다
terraform plan        # 터미널 2
```
✅ 예상 결과 (터미널 2): `Error acquiring the state lock` + 락을 잡고 있는 사람/시간 정보

> 💡 버킷 버전 관리를 켜뒀기 때문에, state가 망가져도 S3에서 이전 버전으로 되돌릴 수 있다.
> ⚠️ 버킷은 `terraform destroy`로 지워지지 않는다. 실습을 완전히 끝낼 때 직접 지운다 (`aws s3 rb s3://$BUCKET --force` + 버전 객체 삭제).

### 🅰 🅱: 개념만 정리
- 혼자 하는 실습이면 로컬 state로 충분하다. 대신 노트북 디스크가 날아가면 state도 같이 날아간다.
- 사내에 GitLab이 있다면 GitLab의 **Terraform state 기능**(HTTP backend)이 가장 손쉬운 선택지다.
- S3 호환 스토리지(MinIO 등)가 있다면 S3 backend를 그대로 쓸 수 있다.

---

## Step 8. 일부러 망가뜨리기 💥
- [ ] 모듈 호출에서 필수 입력 하나(`cpu`)를 빼고 plan → `Missing required argument`
- [ ] 🅱 두 VM에 같은 `vm_id`를 넣고 apply → 어느 단계에서 실패하는지
- [ ] `vms`의 역할 이름을 `web-server`처럼 하이픈으로 → `ansible-inventory --graph`에서 경고 확인
- [ ] `inventory.tftpl`에서 `~`를 전부 빼고 apply → 빈 줄 비교

---

## ✅ 정리하며 확인할 것
- [ ] 공유 리소스와 VM별 리소스를 나누는 기준을 설명할 수 있다
- [ ] 모듈의 입력/출력으로만 값이 오간다는 것을 안다
- [ ] Terraform output → 인벤토리 파일 흐름을 그릴 수 있다
- [ ] `moved`가 없으면 이름만 바꿔도 재생성된다는 것을 안다

> ⚠️ **destroy 하지 않는다.** 이 VM 3대와 `generated/hosts.ini`를 04, 05에서 쓴다. (🅲 AWS는 그날 끝나면 destroy, 다음 날 apply)

👉 다음: [04_ansible-basics](../04_ansible-basics/README.md)
