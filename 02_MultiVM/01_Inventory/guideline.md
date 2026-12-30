# M01 · 인벤토리 자동 생성

**목표** — `terraform apply`가 끝나면 VM의 DHCP 주소를 담은 `inventory.ini`가 생성되게 한다. 작업 위치는 [M00](../00_Terraform/guideline.md)의 `02_MultiVM/lab/`이다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/02_MultiVM/00_Terraform/lab"
```

## 1. 별칭과 IPv4 연결하기

새 파일 `addresses.tf`에 [libvirt 0.9.9 주소 데이터 소스](https://github.com/dmacvicar/terraform-provider-libvirt/blob/v0.9.9/docs/data-sources/domain_interface_addresses.md)를 추가한다. 아래는 주소를 읽는 부분이다. 아래 2절의 예제를 사용하면 주소 계산과 출력은 `inventory.tf`에 함께 정의된다. 같은 이름의 블록을 두 번 선언하지 않는다.

```bash
cat > addresses.tf <<'EOF'
data "libvirt_domain_interface_addresses" "node" {
  for_each = libvirt_domain.node
  domain   = each.value.id
  source   = "lease"
}
EOF
```

1. `terraform plan` 후 `terraform console`에서 `data.libvirt_domain_interface_addresses.node["web01"].interfaces`를 살핀다. 값이 아직 미정이면 데이터 소스 추가만 먼저 적용한 후 다시 조회한다.
2. `locals`의 `ips` 맵에 별칭별 IPv4 하나를 넣는다. 각 노드에서 `flatten(node.interfaces[*].addrs)`로 주소 목록을 모으고 `[for a in addresses : a.addr if a.type == "ipv4"]`로 필터링한다. 여기서 `node`와 `addresses`는 각각 노드 조회 결과와 주소 목록을 가리킨다. `one(...)`은 빈 목록에서 null을 반환하므로 비어 있거나 중복된 주소로 인벤토리를 만들지 않도록 검사한다.
3. `output "ips"`에서 이 맵을 출력한다. `virsh -c qemu:///system net-dhcp-leases default`와 각 도메인의 `domiflist`를 대조한다. 주소가 비면 VM 부팅과 DHCP를 확인한 뒤 다시 계획한다.

## 2. 파일 생성하기

[T02](../../00_Terraform/02_State_and_Drift/guideline.md)에서 쓴 `hashicorp/local`을 기존 `required_providers`에 추가하고 `terraform init`을 다시 실행한다. `inventory.tf`에 `local_file.inventory`를 작성한다.

- `filename`은 `"${path.module}/inventory.ini"`, `file_permission`은 `"0600"`이다.
- `content`에는 [templatefile](https://developer.hashicorp.com/terraform/language/functions/templatefile)을 사용한다. `inventory.ini.tftpl`에 `nodes = local.nodes`, `ips = local.ips`를 넘긴다.
- 템플릿은 `%{ for ... }`와 `%{ if ... }`를 활용한다. 역할이 `web`인 키만 `[web]`에, `loadbalancer`인 키만 `[loadbalancer]`에 넣는다. 전용 프록시가 없으면 `[loadbalancer]`에도 `web01`을 넣는다. 같은 별칭이 두 그룹에 속해도 한 대다.
- `[all:vars]`에 `ansible_user=ubuntu`와 `ansible_ssh_private_key_file=~/.ssh/iac_lab`을 둔다. 개인키 내용은 읽지 않는다.

두 대일 때의 예상 모양이다. 예시 주소는 실제 DHCP 결과로 바뀌어야 한다.

```ini
[web]
web01 ansible_host=192.168.122.21
web02 ansible_host=192.168.122.22

[loadbalancer]
web01

[all:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=~/.ssh/iac_lab
```

### 인벤토리 생성 예제

기존 `required_providers` 안에 `local = { source = "hashicorp/local", version = "~> 2.5" }`을 추가한다. 아래 코드는 앞에서 선언한 데이터 소스를 참조한다.

M00의 versions.tf 전체를 교체한다.

```bash
cat > versions.tf <<'EOF'
terraform {
  required_providers {
    libvirt = { source = "dmacvicar/libvirt", version = "0.9.9" }
    local   = { source = "hashicorp/local", version = "~> 2.5" }
  }
}
provider "libvirt" {
  uri = "qemu:///system"
}
EOF
terraform init
```

`inventory.tf`

```bash
cat > inventory.tf <<'EOF'
locals {
  ips = {
    for key, node in data.libvirt_domain_interface_addresses.node :
    key => try(one([for a in flatten(node.interfaces[*].addrs) : a.addr if a.type == "ipv4"]), null)
  }
}

output "ips" { value = local.ips }

resource "local_file" "inventory" {
  filename        = "${path.module}/inventory.ini"
  file_permission = "0600"
  content = templatefile("${path.module}/inventory.ini.tftpl", {
    nodes = local.nodes
    ips   = local.ips
  })
  lifecycle {
    precondition {
      condition     = length(distinct(compact(values(local.ips)))) == length(local.nodes)
      error_message = "각 VM에 서로 다른 IPv4가 하나씩 필요합니다."
    }
  }
}
EOF
```

`inventory.ini.tftpl`

```bash
cat > inventory.ini.tftpl <<'EOF'
[web]
%{ for key, node in nodes ~}
%{ if node.role == "web" ~}
${key} ansible_host=${coalesce(ips[key], "INVALID")}
%{ endif ~}
%{ endfor ~}

[loadbalancer]
%{ if contains(values(nodes)[*].role, "loadbalancer") ~}
%{ for key, node in nodes ~}
%{ if node.role == "loadbalancer" ~}
${key} ansible_host=${coalesce(ips[key], "INVALID")}
%{ endif ~}
%{ endfor ~}
%{ else ~}
web01
%{ endif ~}

[all:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=~/.ssh/iac_lab
EOF
```

추가 대상이 인벤토리 파일 하나인지 확인하고 적용한다.

```bash
terraform fmt
terraform validate
terraform plan
terraform apply
cat inventory.ini
virsh -c qemu:///system net-dhcp-leases default
```

## 3. Ansible 접속 확인

`terraform plan`에서 VM 교체가 없는지 검토하고 적용한다. `ansible.cfg`에 다음을 작성한다. 이후 `-i` 생략 시 이 파일을 사용한다.

```bash
cat > ansible.cfg <<'EOF'
[defaults]
inventory = ./inventory.ini
forks = 2
EOF
```

```bash
terraform output ips
ansible --version
ansible-inventory --graph
ansible all --list-hosts
```

`ansible --version`의 설정 파일 경로가 이 폴더인지 확인한다. [A01](../../01_Ansible/01_Inventory_and_SSH/guideline.md)처럼 각 IP의 SSH 호스트 키와 사용자, 호스트 이름을 확인한다. 새로 만든 VM마다 아래를 한 번씩 실행한다.

```bash
read -rp '확인할 VM IPv4 > ' VM_IP
ssh -i ~/.ssh/iac_lab "ubuntu@$VM_IP" 'cloud-init status --wait && hostname && sudo -n true'
```

```bash
ansible all -m ansible.builtin.ping
ansible loadbalancer --list-hosts
```

## 완료 기준

- [ ] `ansible all -m ansible.builtin.ping` 결과에 서로 다른 두 호스트의 `pong`이 보인다.
- [ ] `ansible loadbalancer --list-hosts`에는 `web01` 하나만 보인다.
- [ ] `inventory.ini`는 생성 결과다. 주소가 달라지면 Terraform을 다시 계획·적용하고, 템플릿을 고칠 때만 원본 파일을 편집한다.

---

[← M00 · Terraform으로 VM 두 대 만들기](../00_Terraform/guideline.md) · [전체 로드맵](../../README.md) · [M02 · 웹 서버 동시 구성 →](../02_Web_Cluster/guideline.md)
