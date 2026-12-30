# T05 · Terraform으로 KVM 게스트 한 대 만들기

**목표** — `lab-web01`이 공개키로 부팅되고 호스트에서 SSH로 접속되는 상태까지 만든다. 웹 서버 구성은 A02부터 맡는다. 이 폴더에 `lab/`을 만들고 아래 파일을 직접 작성한다. 이 작업 폴더와 state는 A06까지 보관한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/05_Libvirt_VM/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/05_Libvirt_VM/lab"
```

## 1. 공급자 연결

`versions.tf`에 아래 연결 정보를 작성한다. 이 과정은 [dmacvicar/libvirt 0.9.9](https://github.com/dmacvicar/terraform-provider-libvirt/releases/tag/v0.9.9)의 스키마를 기준으로 한다. 0.8의 `disk {}`, `network_interface {}` 예제는 문법이 다르다.

```bash
cat > versions.tf <<'EOF'
terraform {
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.9.9"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}
EOF
```

`terraform init`을 실행한다. 아래 각 단계에서 `terraform fmt`와 `terraform validate`로 속성 이름을 확인한다. 막히면 `terraform providers schema -json | less`로 실제 설치한 스키마를 조회한다.

## 2. 부팅 디스크와 첫 부팅 설정

`storage.tf`와 `cloudinit.tf`에 다음 네 리소스를 정의한다. 볼륨은 모두 기존 `default` 풀에 만든다. 참조로 연결하면 Terraform이 생성 순서를 계산한다.

| 리소스 주소 | 직접 작성할 설정 |
| --- | --- |
| `libvirt_volume.base` | 이름은 `lab-web01-base.qcow2`. `create.content.url`에 T04의 이미지 절대 경로를 넣는다. `pathexpand("~/.cache/iac-lab/ubuntu-24.04-server-cloudimg-amd64.img")`를 활용한다. |
| `libvirt_volume.root` | 이름은 `lab-web01-root.qcow2`. `capacity = 12 * 1024 * 1024 * 1024`로 지정한다. `backing_store`의 `path`는 `libvirt_volume.base.path`, `format`은 `{ type = "qcow2" }`다. 이 디스크에 게스트 변경분이 기록된다. |
| `libvirt_cloudinit_disk.seed` | `name`은 `lab-web01-seed.iso`. `meta_data`에는 `instance-id`와 `local-hostname`을 `lab-web01`로 넣은 YAML을 준다. `user_data`는 아래 템플릿으로 만든다. |
| `libvirt_volume.seed` | ISO를 풀에 올린다. `name`은 `lab-web01-seed.iso`, `create.content.url`은 `libvirt_cloudinit_disk.seed.path`로 한다. |

두 qcow2 볼륨에는 `target = { format = { type = "qcow2" } }`를 둔다. 표의 점 표기는 중첩을 의미한다. 예를 들어 ISO 업로드 설정은 `create = { content = { url = libvirt_cloudinit_disk.seed.path } }`다.

`user-data.yaml.tftpl`에는 다음 형태로 기본 사용자 `ubuntu`의 키를 넣는다. `#cloud-config`는 첫 줄에 유지한다.

```bash
cat > user-data.yaml.tftpl <<'EOF'
#cloud-config
ssh_pwauth: false
ssh_authorized_keys:
  - ${public_key}
EOF
```

`templatefile("${path.module}/user-data.yaml.tftpl", { public_key = trimspace(file(pathexpand("~/.ssh/iac_lab.pub"))) })`로 템플릿을 읽는다. 개인키와 비밀번호는 넣지 않는다. 첫 부팅이 끝난 디스크에서는 user-data만 바꿔도 초기화 작업이 다시 실행되지 않을 수 있다.

## 3. VM과 네트워크

`main.tf`의 `libvirt_domain.web`에 아래 조건을 구현한다. [도메인](https://registry.terraform.io/providers/dmacvicar/libvirt/0.9.9/docs/resources/domain), [볼륨](https://registry.terraform.io/providers/dmacvicar/libvirt/0.9.9/docs/resources/volume), [cloud-init 디스크](https://registry.terraform.io/providers/dmacvicar/libvirt/0.9.9/docs/resources/cloudinit_disk) 문서를 함께 연다.

- 이름은 `lab-web01`, `type = "kvm"`, `running = true`, `vcpu = 1`, `memory = 1536`, `memory_unit = "MiB"`로 설정한다. `os`에 `type = "hvm"`, `type_arch = "x86_64"`, `type_machine = "q35"`를 지정하고 `features`에 ACPI를 켠다.
- `devices.disks`는 두 요소를 가진 리스트다. 첫 장치는 root 볼륨을 `virtio` 버스의 `vda`로 연결한다. `driver`는 `{ name = "qemu", type = "qcow2" }`다. 둘째 장치는 seed 볼륨을 `device = "cdrom"`, `target = { bus = "sata", dev = "sda" }`로 연결한다.
- 각 디스크에서 `source = { volume = { pool = libvirt_volume.root.pool, volume = libvirt_volume.root.name } }` 형태로 참조한다. CD-ROM에서는 두 참조를 모두 `seed`로 바꾼다.
- `devices.interfaces`에 NIC 하나를 둔다. `type = "network"`, `model = { type = "virtio" }`, `source = { network = { network = "default" } }`로 지정한다.
- `outputs.tf`에 `vm_name`을 선언하고 `libvirt_domain.web.name`을 출력한다. IP는 첫 부팅 후 DHCP에서 조회한다.

### 파일별 예제

`storage.tf`

```bash
cat > storage.tf <<'EOF'
resource "libvirt_volume" "base" {
  name   = "lab-web01-base.qcow2"
  pool   = "default"
  target = { format = { type = "qcow2" } }
  create = { content = { url = pathexpand("~/.cache/iac-lab/ubuntu-24.04-server-cloudimg-amd64.img") } }
}

resource "libvirt_volume" "root" {
  name     = "lab-web01-root.qcow2"
  pool     = "default"
  capacity = 12 * 1024 * 1024 * 1024
  target   = { format = { type = "qcow2" } }
  backing_store = {
    path   = libvirt_volume.base.path
    format = { type = "qcow2" }
  }
}
EOF
```

`cloudinit.tf`

```bash
cat > cloudinit.tf <<'EOF'
resource "libvirt_cloudinit_disk" "seed" {
  name = "lab-web01-seed.iso"
  meta_data = yamlencode({
    instance-id    = "lab-web01"
    local-hostname = "lab-web01"
  })
  user_data = templatefile("${path.module}/user-data.yaml.tftpl", {
    public_key = trimspace(file(pathexpand("~/.ssh/iac_lab.pub")))
  })
}

resource "libvirt_volume" "seed" {
  name   = "lab-web01-seed.iso"
  pool   = "default"
  create = { content = { url = libvirt_cloudinit_disk.seed.path } }
}
EOF
```

`main.tf`

```bash
cat > main.tf <<'EOF'
resource "libvirt_domain" "web" {
  name        = "lab-web01"
  type        = "kvm"
  running     = true
  vcpu        = 1
  memory      = 1536
  memory_unit = "MiB"
  os          = { type = "hvm", type_arch = "x86_64", type_machine = "q35" }
  features    = { acpi = true }
  devices = {
    disks = [
      {
        device = "disk"
        driver = { name = "qemu", type = "qcow2" }
        source = { volume = { pool = libvirt_volume.root.pool, volume = libvirt_volume.root.name } }
        target = { bus = "virtio", dev = "vda" }
      },
      {
        device = "cdrom"
        driver = { name = "qemu", type = "raw" }
        source = { volume = { pool = libvirt_volume.seed.pool, volume = libvirt_volume.seed.name } }
        target = { bus = "sata", dev = "sda" }
      }
    ]
    interfaces = [{
      type   = "network"
      model  = { type = "virtio" }
      source = { network = { network = "default" } }
    }]
  }
}
EOF
```

`outputs.tf`

```bash
cat > outputs.tf <<'EOF'
output "vm_name" { value = libvirt_domain.web.name }
EOF
```

## 4. 적용과 인수 확인

```bash
terraform init
terraform fmt
terraform validate
terraform plan
```

새 리소스 다섯 개만 있는지 확인한다. 공용 네트워크나 풀을 변경하거나 기존 자원을 삭제하는 계획이 있으면 원인을 먼저 확인한다.

```bash
terraform apply
vm=$(terraform output -raw vm_name)
virsh -c qemu:///system dominfo "$vm"
virsh -c qemu:///system domiflist "$vm"
virsh -c qemu:///system domifaddr "$vm" --source lease
virsh -c qemu:///system net-dhcp-leases default
```

MAC 주소가 일치하는 IPv4를 찾는다. 주소가 비었으면 첫 부팅을 기다렸다 다시 확인한다. 아래 프롬프트에는 `/24`를 뺀 주소를 입력한다.

```bash
read -rp 'VM IPv4 > ' VM_IP
ssh -i ~/.ssh/iac_lab "ubuntu@$VM_IP" 'cloud-init status --wait && hostname && python3 --version && sudo -n true'
terraform plan
```

- [ ] SSH 대상이 방금 만든 VM인지 확인했고 `status: done`, 호스트 이름, Python 버전을 확인했다.
- [ ] 다시 계획했을 때 변경이 없다. [A01](../../01_Ansible/01_Inventory_and_SSH/guideline.md)에서 쓸 사용자, 주소, 키 경로를 알고 있다.

## 막혔을 때

| 증상 | 먼저 확인할 항목 |
| --- | --- |
| `virsh`는 되는데 공급자에서 `libvirt-sock` 연결 실패 | 모듈형 설치에서 `systemctl status virtproxyd.socket`과 [README](../../README.md#kvm-check)의 소켓 설정 확인 |
| 볼륨 읽기 실패 | 호스트에서 원본을 읽을 수 있는지, VM이 풀 안의 볼륨을 참조하는지 확인한다. SELinux는 켜 둔다. |
| IP가 없음 | VM 실행 상태, `default` 네트워크, NIC의 MAC과 DHCP 임대 목록을 차례로 대조한다. |
| SSH 공개키 거부 | 사용자 `ubuntu`, 공개키와 개인키의 쌍, seed ISO 연결과 YAML 들여쓰기를 확인한다. |

**선택 사항** A01로 넘어가면 다음 블록 전체를 건너뛴다.

```bash
terraform state list
terraform plan -destroy
# A01을 진행하지 않고 다섯 리소스만 정리할 때
terraform destroy
virsh -c qemu:///system list --all
```

실습을 이어 갈 때는 VM을 유지한다. 여기서 끝내려면 [정리 절차](../../README.md)를 따른다.

---

[← T04 · KVM 실습 준비](../04_KVM_Preparation/guideline.md) · [전체 로드맵](../../README.md) · [A00 · 로컬에서 시작 →](../../01_Ansible/00_Localhost/guideline.md)
