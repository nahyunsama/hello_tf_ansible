# T03 · 한 모듈로 여러 노드 표현하기

**목표** — 여러 대의 구성을 VM을 띄우지 않고 연습한다. 이름을 키로 삼아 한 항목만 교체했을 때 다른 항목이 유지되는지 확인한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. 파일명 아래의 코드 전문을 편집기에 붙여 넣고 저장한다. Bash 블록은 터미널에서 실행한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/03_Modules/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/03_Modules/lab"
```

## 직접 설계하기

이 폴더의 `lab/`에 아래 구조를 만든다. 명령은 항상 상위 `lab/`에서 실행한다.

```text
lab/
├── main.tf
├── outputs.tf
└── modules/
    └── node/
        ├── variables.tf
        ├── main.tf
        └── outputs.tf
```

## 파일별 예제

T01을 마친 뒤 실행한다. 파일이 없으면 T01 가이드의 예제 세 개를 각각 저장한다.

```bash
mkdir -p modules/node
cp "$ROOT"/00_Terraform/01_HCL/lab/{variables,main,outputs}.tf modules/node/
ls modules/node
```

[T01의 세 파일](../01_HCL/guideline.md#파일별-예제)을 `modules/node/` 안에 둔다. 아래 두 파일은 루트에 둔다. 루트에서 전달한 값이 자식 변수의 기본값보다 우선한다.

`main.tf`

```hcl
locals {
  nodes = { web01 = 1536, web02 = 1024 }
}

module "node" {
  source     = "./modules/node"
  for_each   = local.nodes
  name       = each.key
  memory_mib = each.value
}
```

`outputs.tf`

```hcl
output "specs" {
  value = { for key, node in module.node : key => node.spec }
}
```

## 키와 값에 따른 계획 비교

1. 자식 모듈 `node`는 `name`과 `memory_mib`를 입력받는다. T01에서 만든 `terraform_data.spec`과 검증 규칙을 재사용한다. 출력 이름은 `spec`으로 한다.
2. 루트의 `locals`에 `nodes = { web01 = 1536, web02 = 1024 }`를 둔다. `module "node"`의 `source`는 `"./modules/node"`, `for_each`는 `local.nodes`로 지정한다. `each.key`와 `each.value`를 어떤 입력에 넘길지 결정한다.
3. `outputs.tf`에 두 모듈의 결과를 하나의 맵으로 모은다. 힌트는 `{ for key, node in module.node : key => node.spec }`이다.
4. `terraform init`, `terraform fmt -recursive`, `terraform validate`, `terraform plan`, `terraform apply` 순으로 진행한다. `terraform state list`에서 두 주소를 비교한다.
5. `web02`만 `web03`으로 바꿔 계획을 읽는다. 이어 이름을 되돌리고 메모리만 1536으로 바꿔 다시 계획한다. 두 실험 사이에 적용하지 않는다.

두 실험의 계획은 읽기만 한다. 원래 값으로 복원한 뒤 변경이 없으면 정리한다.

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
terraform state list
terraform output specs
```

`main.tf`

```hcl
locals {
  nodes = { web01 = 1536, web03 = 1024 }
}

module "node" {
  source     = "./modules/node"
  for_each   = local.nodes
  name       = each.key
  memory_mib = each.value
}
```

```bash
terraform plan
```

`main.tf`

```hcl
locals {
  nodes = { web01 = 1536, web02 = 1536 }
}

module "node" {
  source     = "./modules/node"
  for_each   = local.nodes
  name       = each.key
  memory_mib = each.value
}
```

```bash
terraform plan
```

`main.tf`

```hcl
locals {
  nodes = { web01 = 1536, web02 = 1024 }
}

module "node" {
  source     = "./modules/node"
  for_each   = local.nodes
  name       = each.key
  memory_mib = each.value
}
```

```bash
terraform fmt
terraform plan
terraform destroy
```

## 완료 기준

- [ ] 이름을 바꾼 계획에서 `web01`은 그대로이고 `web02` 삭제와 `web03` 추가가 보인다.
- [ ] 메모리만 바꾼 계획에서는 기존 키가 유지된다. 키와 단순 입력값의 차이를 설명할 수 있다.
- [ ] `terraform destroy`로 모의 리소스를 정리했다. 실제 VM 실습은 `web01` 한 대로 진행한다.

참고 자료는 [모듈 호출](https://developer.hashicorp.com/terraform/language/modules/syntax)과 [for_each](https://developer.hashicorp.com/terraform/language/meta-arguments/for_each)다.

---

[← T02 · State와 드리프트](../02_State_and_Drift/guideline.md) · [전체 로드맵](../../README.md) · [T04 · KVM 실습 준비 →](../04_KVM_Preparation/guideline.md)
