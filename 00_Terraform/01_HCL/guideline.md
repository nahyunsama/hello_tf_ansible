# T01 · HCL로 VM 사양 표현하기

**목표** — 사용자 입력(`variable`), 계산한 값(`locals`), 밖으로 보여 줄 값(`output`)을 나눈다. 이 세션에서는 사양만 계산한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/01_HCL/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/01_HCL/lab"
```

## 사양표 만들기

이 폴더에 새 `lab/`을 만들고 그 안에서 작업한다. T00의 state를 복사할 필요가 없다.

| 파일 | 직접 작성할 내용 |
| --- | --- |
| `variables.tf` | `name`은 문자열로 기본값 `web01`, `memory_mib`는 숫자로 기본값 1536, `tags`는 `map(string)`으로 기본값 `{ env = "local" }` |
| `main.tf` | `locals`에서 이름 앞에 `lab-`을 붙이고 MiB를 GiB로 환산한다. 사양 객체를 `terraform_data.spec`의 `input`으로 넘긴다. |
| `outputs.tf` | `spec`이라는 출력으로 리소스의 `output`을 노출한다. |

## 파일별 예제

`variables.tf`

```bash
cat > variables.tf <<'EOF'
variable "name" {
  type    = string
  default = "web01"
}

variable "memory_mib" {
  type    = number
  default = 1536
  validation {
    condition     = var.memory_mib >= 1024 && var.memory_mib <= 2048
    error_message = "메모리는 1024~2048 MiB 범위여야 합니다."
  }
}

variable "tags" {
  type    = map(string)
  default = { env = "local" }
}
EOF
```

`main.tf`

```bash
cat > main.tf <<'EOF'
locals {
  spec = {
    name       = "lab-${var.name}"
    memory_mib = var.memory_mib
    memory_gib = var.memory_mib / 1024
    tags       = merge(var.tags, { managed_by = "terraform" })
  }
}

resource "terraform_data" "spec" {
  input = local.spec
}
EOF
```

`outputs.tf`

```bash
cat > outputs.tf <<'EOF'
output "spec" { value = terraform_data.spec.output }
EOF
```

## 입력에 따른 변화 확인

기본값으로 계산한 `local.spec.memory_gib`는 1.5다. 다음 실험의 `-var`는 해당 명령에만 적용되며 파일의 기본값은 그대로 남는다.

1. `memory_mib` 선언 안에 `validation`을 두고 이 실습에서 허용할 범위를 1024~2048로 제한한다. 조건에는 `var.memory_mib`, `>=`, `&&`, `<=`를 쓴다. 오류 문구에 단위도 적는다.
2. `terraform init` 후 `terraform console`에서 아래 식을 하나씩 평가한다. 끝나면 `exit`로 나온다.

   ```hcl
   "lab-${var.name}"
   var.memory_mib / 1024
   merge(var.tags, { managed_by = "terraform" })
   ```

3. `terraform fmt`, `terraform validate`, `terraform plan`을 차례로 실행한다. 이어 `terraform plan -var='memory_mib=8192'`를 실행해 의도한 오류가 발생하는지 확인한다.
4. `terraform apply -var='memory_mib=2048'` 후 `terraform output -json spec`에서 2GiB를 찾는다. 다음에 옵션 없이 `terraform plan`을 하면 왜 다시 1536MiB가 제안되는지 설명한다.
5. 정리할 때 `terraform destroy`를 실행한다.

위 실험을 명령으로 따라 하기

```bash
terraform init
terraform console <<<'var.memory_mib / 1024'
terraform fmt
terraform validate
terraform plan
terraform plan -var='memory_mib=8192' # 이 줄만 검증 실패가 정상
terraform apply -var='memory_mib=2048'
terraform output -json spec
terraform plan
terraform destroy
```

## 완료 기준

- [ ] 기본값과 명령행 입력 중 무엇이 적용되는지 결과로 확인했다.
- [ ] 잘못된 입력을 적용 전에 거부했고, 계산식과 출력을 별도 파일로 분리해도 같은 디렉터리에서 서로 참조할 수 있다.

막히면 [입력 변수와 검증](https://developer.hashicorp.com/terraform/language/values/variables)을 참고한다.

---

[← T00 · Terraform 작업 흐름](../00_Workflow/guideline.md) · [전체 로드맵](../../README.md) · [T02 · State와 드리프트 →](../02_State_and_Drift/guideline.md)
