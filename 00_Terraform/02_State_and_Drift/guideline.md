# T02 · 코드 밖에서 생긴 변경 추적하기

**목표** — 코드가 기대하는 내용, 디스크에 있는 파일, Terraform이 마지막으로 기억한 상태를 구분한다. 외부에서 발생한 차이를 드리프트라고 한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. 파일명 아래의 코드 전문을 편집기에 붙여 넣고 저장한다. Bash 블록은 터미널에서 실행한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/02_State_and_Drift/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/02_State_and_Drift/lab"
```

## 실습 전 준비

새 `lab/`에 들어간다. 인터넷을 통해 [hashicorp/local 공급자](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)를 처음 내려받는다. 이 실습에서만 쓸 `notice.txt`가 없는지 확인한다. 같은 이름의 기존 파일은 덮어쓸 수 있다.

## 파일별 예제

`versions.tf`

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
```

`main.tf`

```hcl
resource "local_file" "notice" {
  filename = "${path.module}/notice.txt"
  content  = "managed\n"
}
```

## 변경을 한 번에 하나씩 관찰하기

1. `versions.tf`의 `terraform` 블록에 `required_providers`를 두고 `local`의 `source`를 `hashicorp/local`, `version`을 `~> 2.5`로 지정한다.
2. `main.tf`에서 `local_file.notice`를 선언한다. `filename`에는 `"${path.module}/notice.txt"`, `content`에는 `"managed\n"`을 사용한다.
3. `terraform init` 후 `.terraform.lock.hcl`에서 선택된 버전을 찾는다. `terraform validate`와 `terraform apply` 후 아래 표를 순서대로 채운다.

| 실험 | 실행 | 관찰할 것 |
| --- | --- | --- |
| 기준선 | `cat notice.txt`, `terraform state show local_file.notice` | 내용과 리소스 주소 |
| 수동 수정 | 편집기에서 notice.txt를 manual 한 줄로 변경, `terraform plan` | 공급자가 파일을 새로 만들겠다고 하는지, 수정하겠다고 하는지 |
| 복구 | `terraform apply`, `cat notice.txt` | 어떤 값이 남았는지 |
| 코드 변경 | HCL의 내용을 `"version 2\n"`로 수정 후 `terraform plan` | 이전 계획과 기호가 같은지 |
| 재확인 | `terraform apply`, `terraform plan` | 변경이 0건인지 |

공급자는 파일의 체크섬도 확인한다. 외부 수정이 파일 부재로 판단되어 생성 계획으로 보일 수 있다. 계획 표시를 먼저 읽고 리소스가 항상 제자리에서 수정된다고 가정하지 않는다.

표의 순서대로 한 줄씩 실행한다. 첫 적용 전에 기존 notice.txt가 없는지 확인한다.

```bash
terraform init
grep version .terraform.lock.hcl
terraform fmt
terraform validate
terraform apply
cat notice.txt
terraform state show local_file.notice
```

편집기에서 다음 내용으로 저장한다.

`notice.txt`

```text
manual
```

```bash
terraform plan
terraform apply
cat notice.txt
```

`main.tf`

```hcl
resource "local_file" "notice" {
  filename = "${path.module}/notice.txt"
  content  = "version 2\n"
}
```

```bash
terraform plan
terraform apply
cat notice.txt
terraform plan
terraform destroy
test ! -e notice.txt && echo '삭제 확인'
```

## 완료 기준 및 정리

- [ ] `.terraform.lock.hcl`에 기록된 공급자 버전과 `terraform.tfstate`가 추적하는 객체의 차이를 설명했다.
- [ ] `terraform destroy` 후 `notice.txt`가 사라지고 직접 작성한 코드가 남았는지 확인했다.

state를 직접 편집하거나 Git에 올리지 않는다. [Terraform state의 목적](https://developer.hashicorp.com/terraform/language/state/purpose)을 읽고 객체의 실제 식별자가 왜 필요한지 생각해 본다.

---

[← T01 · HCL과 변수](../01_HCL/guideline.md) · [전체 로드맵](../../README.md) · [T03 · 모듈과 반복 →](../03_Modules/guideline.md)
