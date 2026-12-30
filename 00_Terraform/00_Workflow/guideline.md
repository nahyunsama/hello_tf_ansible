# T00 · 첫 리소스의 생애 주기

**목표** — 코드를 저장한 시점, 변경을 예측한 시점, 실제로 반영한 시점을 구분한다. VM이나 클라우드 계정 없이 Terraform 내장 리소스인 [terraform_data](https://developer.hashicorp.com/terraform/language/resources/terraform-data)를 쓴다.

## 직접 해보기

이 가이드 옆에서 `mkdir -p lab && cd lab`을 실행한다. `main.tf`에 아래 내용을 직접 입력한다. `resource` 뒤의 두 이름을 점으로 이으면 Terraform이 이 객체를 찾는 주소가 된다.

```hcl
resource "terraform_data" "greeting" {
  input = "hello, IaC"
}

output "message" {
  value = terraform_data.greeting.output
}
```

저장소에 포함된 [lab/main.tf](lab/main.tf)를 그대로 사용해도 된다. 이미 실습한 폴더라면 먼저 초기화 후 `terraform state list`로 기존 주소를 확인한다. 빈 state에서 시작하면 첫 계획은 `1 to add`, 같은 코드로 적용한 직후에는 `No changes`가 예상된다.

1. 아래 명령을 한 줄씩 실행한다. `init`은 작업 폴더를 초기화하고 `fmt`는 서식을 정리한다. `validate`가 성공한 뒤 계획에서 `+`가 붙은 리소스와 아직 모르는 값(`known after apply`)을 찾는다.

   ```bash
   terraform init
   terraform fmt
   terraform validate
   terraform plan
   ```

2. 추가될 리소스가 하나인지 확인한 다음 적용한다. `apply`가 다시 보여 주는 계획을 읽고 맞으면 `yes`를 입력한다.

   ```bash
   terraform apply
   terraform state list
   terraform output -raw message
   terraform plan
   ```

3. `input` 문자열 끝에 이름을 붙인다. `terraform plan`에서 `~`가 가리키는 변경을 읽고 적용한다. `terraform state show terraform_data.greeting`으로 바뀐 입력과 출력을 찾는다.
4. `terraform plan -destroy`에서 삭제할 주소를 확인하고 `terraform destroy`를 실행한다. `terraform state list`가 비면 정리 완료다.

## 완료 기준

- [x] 코드 변경 없이 두 번째로 계획했을 때 `No changes`가 나온 이유를 설명할 수 있다.
- [x] 삭제 후에도 `main.tf`가 남는다. 지금 다시 `plan`을 하면 무엇이 생길지 먼저 적고 확인했다.

여기서 `terraform_data`는 값을 state에 담는다. 실제 가상 머신은 T05에서 만든다.

---

[전체 로드맵](../../README.md) · [T01 · HCL과 변수 →](../01_HCL/guideline.md)
