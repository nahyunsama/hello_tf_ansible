# 01_terraform-basics: 인프라 없이 Terraform 기초 익히기

VM을 만들기 전에, **내 노트북의 파일**을 만들고 지우면서 Terraform의 동작 방식부터 익힌다. 돈도 안 들고, 망가져도 `rm -rf` 하면 끝이라 마음껏 실험할 수 있다.

> 🖥️ **환경 무관**: 🅰 🅱 🅲 어느 환경을 골랐든 이 실습은 노트북에서만 진행한다.

## 만들 구조
```
terraform 코드 (.tf)  ──plan──▶  "이렇게 바뀔 예정" 미리 보기
        │
        └──apply──▶  random_pet (랜덤 이름)  ──▶  local_file (out/*.txt)
                            │
                            ▼
                  terraform.tfstate  ← "내가 만든 것" 기록
```

| 사용할 provider | 하는 일 |
|---|---|
| `hashicorp/random` | 랜덤 이름(`random_pet`), 랜덤 문자열 생성. 실제 인프라 없음 |
| `hashicorp/local` | 내 컴퓨터에 파일(`local_file`) 생성 |

## 학습 키워드
HCL 문법 · Provider · `init` / `plan` / `apply` / `destroy` · State · Variable / Output / tfvars · count vs for_each · 드리프트 · `-replace`

## 체크리스트
- [ ] `terraform init`으로 provider 내려받기, `.terraform/`와 `.terraform.lock.hcl` 확인
- [ ] `random_pet` + `local_file`로 파일 만들기 (plan → apply)
- [ ] 리소스 간 참조(`random_pet.server.id`)로 생기는 의존성 이해, `terraform graph`
- [ ] `terraform.tfstate` 들여다보기, `terraform state list/show`
- [ ] variable, output, `terraform.tfvars`, `-var` 우선순위
- [ ] count로 만든 목록에서 중간 하나를 빼면 생기는 일 vs for_each
- [ ] 드리프트: 파일을 수동으로 지우고 plan
- [ ] `terraform apply -replace`로 특정 리소스만 다시 만들기
- [ ] `terraform console`로 함수 실험
- [ ] 일부러 망가뜨리기: state 파일을 지우면 Terraform은 무엇을 "잊는가"
- [ ] `terraform destroy`

## 최종 파일 구조
```
01_terraform-basics/
├── README.md
├── guideline.md       ← 실습 가이드
├── versions.tf        ← Terraform/provider 버전
├── main.tf            ← 리소스
├── variables.tf       ← 입력 변수
├── outputs.tf         ← 출력 값
├── terraform.tfvars   ← 변수 값 (gitignore)
└── out/               ← apply하면 생기는 파일들
```

## 사용법
```bash
cd ~/program/hello_tf_ansible/01_terraform-basics
terraform init
terraform plan
terraform apply
terraform destroy
```

👉 자세한 내용은 [guideline.md](guideline.md)
