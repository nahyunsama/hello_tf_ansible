# M00 · Terraform으로 VM 두 대 만들기

**목표** — 한 번 작성한 VM 구성을 `web01`, `web02`에 적용한다. 두 번째 VM만 삭제하고 다시 추가해도 첫 번째 VM의 ID가 유지되어야 한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. 파일명 아래의 코드 전문을 편집기에 붙여 넣고 저장한다. Bash 블록은 터미널에서 실행한다.

```bash
cd "${ROOT:?ROOT 설정 필요}"
```

## 1. 실습 공간 만들기

[A06](../../01_Ansible/06_End_to_End/guideline.md)에서 단일 VM을 정리한다. [T04](../../00_Terraform/04_KVM_Preparation/guideline.md)의 이미지와 전용 키가 남아 있는지 확인한다. README가 있는 루트에서 다음을 실행한다.

```bash
mkdir -p 02_MultiVM/lab
cd 02_MultiVM/lab
free -h
df -h . /var/lib/libvirt/images
virsh -c qemu:///system list --all
virsh -c qemu:///system vol-list default
```

**M00부터 M05까지 모든 실습 명령은 이 `lab/`에서 실행한다.** 가이드가 있는 여섯 폴더는 읽기용이다. T05에서 직접 작성한 HCL과 템플릿만 참고한다. 기존 state와 `.terraform/`은 복사하지 않는다. `mv-`로 시작하는 이름이 기존 VM이나 볼륨과 겹치면 실습용 접두사를 바꾼다.

## 2. 서버 한 대를 반복 가능한 구성으로 바꾸기

[T05](../../00_Terraform/05_Libvirt_VM/guideline.md)의 공급자와 `qemu:///system` 연결을 유지한다. `locals.tf`에 아래 맵을 작성한다. 키는 Ansible 별칭이자 Terraform이 서버를 구별할 기준이다.

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    web02 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
  }
}
```

| 파일 | 직접 바꿀 부분 |
| --- | --- |
| `storage.tf` | `libvirt_volume.base`는 `mv-base.qcow2` 하나만 만든다. 각 VM은 원본을 backing store로 참조하는 별도 `libvirt_volume.root`를 쓴다. 용량은 `each.value.disk_gib * 1024 * 1024 * 1024`다. |
| `cloudinit.tf` | `libvirt_cloudinit_disk.seed`와 업로드할 `libvirt_volume.seed` 이름에 키를 넣는다. `instance-id`, `local-hostname`도 각각 `mv-web01`, `mv-web02`로 구분한다. |
| `main.tf` | 도메인 주소는 `libvirt_domain.node`, 이름은 `"mv-${each.key}"`로 정한다. CPU와 메모리는 각 노드의 값으로 지정한다. NIC는 기존 `default` NAT 한 개를 사용한다. |
| `outputs.tf` | `{ for key, vm in libvirt_domain.node : key => vm.name }`을 `vm_names`로 출력한다. |

공유 원본을 제외한 네 리소스에 각각 `for_each = local.nodes`를 넣는다. 참조에도 키가 필요하다. 예를 들어 도메인의 루트 볼륨 이름은 `libvirt_volume.root[each.key].name`이다. 두 VM이 같은 쓰기 디스크를 연결하지 않도록 ISO와 디스크 참조를 한 쌍씩 대조한다.

[공급자의 IP 대기 옵션](https://github.com/dmacvicar/terraform-provider-libvirt#getting-domain-ip-addresses)을 참고해 NIC에 `wait_for_ip = { source = "lease", timeout = 180 }`을 추가한다. DHCP 임대를 받아도 SSH와 cloud-init은 아직 준비 중일 수 있다.

T05 파일 두 개만 복사한다. 없으면 T05의 해당 파일 전문을 이 폴더에 저장한다.

```bash
cp "$ROOT"/00_Terraform/05_Libvirt_VM/lab/{versions.tf,user-data.yaml.tftpl} .
cat versions.tf user-data.yaml.tftpl
```

### 파일별 예제

[T05](../../00_Terraform/05_Libvirt_VM/guideline.md)의 `versions.tf`와 `user-data.yaml.tftpl`을 그대로 사용한다. 위의 `locals.tf`와 아래 네 파일을 같은 디렉터리에 둔다.

`storage.tf`

```hcl
resource "libvirt_volume" "base" {
  name   = "mv-base.qcow2"
  pool   = "default"
  target = { format = { type = "qcow2" } }
  create = { content = { url = pathexpand("~/.cache/iac-lab/ubuntu-24.04-server-cloudimg-amd64.img") } }
}

resource "libvirt_volume" "root" {
  for_each = local.nodes
  name     = "mv-${each.key}-root.qcow2"
  pool     = "default"
  capacity = each.value.disk_gib * 1024 * 1024 * 1024
  target   = { format = { type = "qcow2" } }
  backing_store = {
    path   = libvirt_volume.base.path
    format = { type = "qcow2" }
  }
}
```

`cloudinit.tf`

```hcl
resource "libvirt_cloudinit_disk" "seed" {
  for_each = local.nodes
  name     = "mv-${each.key}-seed.iso"
  meta_data = yamlencode({
    instance-id    = "mv-${each.key}"
    local-hostname = "mv-${each.key}"
  })
  user_data = templatefile("${path.module}/user-data.yaml.tftpl", {
    public_key = trimspace(file(pathexpand("~/.ssh/iac_lab.pub")))
  })
}

resource "libvirt_volume" "seed" {
  for_each = local.nodes
  name     = "mv-${each.key}-seed.iso"
  pool     = "default"
  create   = { content = { url = libvirt_cloudinit_disk.seed[each.key].path } }
}
```

`main.tf`

```hcl
resource "libvirt_domain" "node" {
  for_each    = local.nodes
  name        = "mv-${each.key}"
  type        = "kvm"
  running     = true
  vcpu        = each.value.vcpu
  memory      = each.value.memory_mib
  memory_unit = "MiB"
  os          = { type = "hvm", type_arch = "x86_64", type_machine = "q35" }
  features    = { acpi = true }
  devices = {
    disks = [
      {
        device = "disk"
        driver = { name = "qemu", type = "qcow2" }
        source = { volume = { pool = libvirt_volume.root[each.key].pool, volume = libvirt_volume.root[each.key].name } }
        target = { bus = "virtio", dev = "vda" }
      },
      {
        device = "cdrom"
        driver = { name = "qemu", type = "raw" }
        source = { volume = { pool = libvirt_volume.seed[each.key].pool, volume = libvirt_volume.seed[each.key].name } }
        target = { bus = "sata", dev = "sda" }
      }
    ]
    interfaces = [{
      type        = "network"
      wait_for_ip = { source = "lease", timeout = 180 }
      model       = { type = "virtio" }
      source      = { network = { network = "default" } }
    }]
  }
}
```

`outputs.tf`

```hcl
output "vm_names" { value = { for key, vm in libvirt_domain.node : key => vm.name } }
```

## 3. 한 대씩 늘리고 줄이기

1. 먼저 `web02` 한 줄을 주석 처리한다. 아래 명령으로 **공유 원본 1개와 노드 전용 리소스 4개**가 계획되는지 확인한다. 검토 후 `terraform apply`를 실행한다.

   ```bash
   terraform init
   terraform fmt
   terraform validate
   terraform plan
   ```

2. `virsh -c qemu:///system domuuid mv-web01`로 UUID를 기록한다. `web02`를 복원한 뒤 다시 계획한다. 추가 4개, 기존 리소스 변경·삭제 0개라면 적용한다.
3. `web02`의 메모리만 1152로 바꿔 계획을 읽는다. 어느 주소가 변경 또는 교체 대상인가? 적용하지 않고 1024로 되돌린다.
4. 아직 데이터가 없는 `web02`를 맵에서 빼고 계획을 확인한다. 해당 키의 리소스 4개만 제거되는 경우에 적용한다. 다시 두 대로 복원해 적용한다. 이 단계 이후에는 두 대를 유지한다.

아래는 위 실험 전체의 명령이다. 각 apply의 계획이 설명과 다르면 no를 입력한다.

```bash
# 위 1~4번을 처음부터 실행할 때 사용한다. 두 노드가 모두 적힌 예제로 시작한다.
```

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    # web02 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
  }
}
```

```bash
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
first=$(virsh -c qemu:///system domuuid mv-web01)
```

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    web02 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
  }
}
```

```bash
terraform fmt
terraform plan
terraform apply
```

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    web02 = { role = "web", vcpu = 1, memory_mib = 1152, disk_gib = 10 }
  }
}
```

```bash
terraform plan
```

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    # web02 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
  }
}
```

```bash
terraform plan
terraform apply
```

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    web02 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
  }
}
```

```bash
terraform fmt
terraform plan
terraform apply
test "$first" = "$(virsh -c qemu:///system domuuid mv-web01)" && echo 'web01 유지'
terraform plan
```

```bash
terraform output vm_names
terraform state list
virsh -c qemu:///system domuuid mv-web01
virsh -c qemu:///system domblklist mv-web02
free -h
```

## 완료 기준

- [ ] 두 VM의 루트 디스크와 ISO가 다르며 `mv-web01`의 UUID가 처음과 같다.
- [ ] `terraform plan`에 추가 변경이 없다. 호스트가 느려지면 VM을 더 늘리지 않고 [중지 절차](../05_Recovery/guideline.md)를 따른다.

---

[← A06 · 통합 실습](../../01_Ansible/06_End_to_End/guideline.md) · [전체 로드맵](../../README.md) · [M01 · 인벤토리 자동 생성 →](../01_Inventory/guideline.md)
