# 01_terraform-basics: 인프라 없이 Terraform 기초 익히기

VM을 만들기 전에, **내 노트북의 파일**을 만들고 지우면서 Terraform의 동작 방식부터 익힌다. 돈도 안 들고, 망가져도 `rm -rf` 하면 끝이라 마음껏 실험할 수 있다.

> 🖥️ **환경 무관**: 🅰 🅱 🅲 어느 환경을 골랐든 이 실습은 노트북에서만 진행한다.

> 이 문서를 보면서 `.tf` 파일을 **직접 타이핑**하고, `plan`과 `apply` 결과를 하나하나 읽어 본다.
> Terraform 공부의 절반은 **plan 출력을 읽는 능력**이다. 결과를 대충 넘기지 말자.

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

---

## 0. 시작 전에

### Terraform 작업 흐름
```
코드 작성 ──▶ init ──▶ plan ──▶ apply ──▶ (수정) ──▶ plan ──▶ apply ... ──▶ destroy
             provider   "뭐가     실제로
             설치       바뀌나"   반영 + state 기록
```

### HCL 문법 기본
```hcl
# 블록 종류  "타입"          "이름"
resource    "local_file"    "hello" {
  filename = "hello.txt"    # 인자 = 값
  content  = "hi"
}
```
- 리소스 주소는 `<타입>.<이름>` (예: `local_file.hello`). 다른 곳에서 `local_file.hello.filename`처럼 참조한다.
- 문자열 안에서 값을 넣을 때는 `"${...}"`.
- 같은 폴더의 `.tf` 파일은 **전부 합쳐서 하나로** 읽힌다. 파일 이름은 사람을 위한 구분일 뿐이다.

### 현재 상태 확인
```bash
terraform version
cd ~/program/hello_tf_ansible/01_terraform-basics
```

---

## Step 1. 버전 고정하고 init

📄 `versions.tf`
```hcl
terraform {
  required_version = ">= 1.10"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
```

**`~> 3.6`의 뜻**: 3.6 이상, 4.0 미만. 마이너 업데이트는 받고, 메이저(호환성 깨질 수 있음)는 막는다.

### 적용 & 확인
```bash
terraform init
ls -a
cat .terraform.lock.hcl
```
✅ 예상 결과
```
Initializing provider plugins...
- Installing hashicorp/random v3.x.x...
- Installing hashicorp/local v2.x.x...
Terraform has been successfully initialized!
```
- `.terraform/`: 내려받은 provider 바이너리 (커밋 안 함)
- `.terraform.lock.hcl`: **실제로 설치된 정확한 버전 + 해시** (커밋함). 다른 사람/다른 날에도 같은 버전을 쓰게 해준다.

---

## Step 2. 첫 리소스 만들기

📄 `main.tf`
```hcl
resource "random_pet" "server" {
  length = 2
}

resource "local_file" "hello" {
  filename = "${path.module}/out/hello.txt"
  content  = "hello, ${random_pet.server.id}!\n"
}
```

- `path.module`: 지금 이 `.tf` 파일이 있는 폴더
- `random_pet.server.id`를 참조했기 때문에, Terraform은 **random_pet을 먼저 만들고 local_file을 만든다.** 순서를 따로 적지 않아도 참조로 의존성이 생긴다.

### plan 읽기
```bash
terraform fmt        # 들여쓰기, 정렬 자동 정리
terraform validate
terraform plan
```
✅ 예상 결과 (일부)
```
  # local_file.hello will be created
  + resource "local_file" "hello" {
      + content  = (known after apply)
      + filename = "./out/hello.txt"
      ...
    }

  # random_pet.server will be created
  + resource "random_pet" "server" {
      + id     = (known after apply)
      + length = 2
    }

Plan: 2 to add, 0 to change, 0 to destroy.
```
| 기호 | 뜻 |
|---|---|
| `+` | 생성 |
| `-` | 삭제 |
| `~` | 제자리 변경 (update in-place) |
| `-/+` | 삭제 후 재생성 (replace) ⚠️ 서버라면 데이터가 날아간다 |
| `(known after apply)` | 만들어봐야 알 수 있는 값 |

### apply
```bash
terraform apply      # yes 입력
cat out/hello.txt
```
✅ 예상 결과
```
hello, fond-walrus!
```

### 한 번 더 apply 해보기
```bash
terraform apply
```
✅ `No changes. Your infrastructure matches the configuration.`
→ 이미 원하는 상태라서 아무것도 안 한다. 이것이 **선언형 + 멱등성**이다.

### 의존성 그래프 보기 (선택)
```bash
terraform graph | grep -- '->'
```

---

## Step 3. State 들여다보기

```bash
ls
cat terraform.tfstate | jq '.resources[] | {type, name}'
terraform state list
terraform state show random_pet.server
```

**State 파일이 하는 일**: "이 코드의 `random_pet.server`가 **실제 세계의 무엇**(`fond-walrus`)인지" 연결해 두는 장부다.
- plan은 **코드 ↔ state ↔ 실제 세계**를 비교해서 차이를 계산한다.
- state가 없으면 Terraform은 자기가 뭘 만들었는지 모른다 (Step 8에서 직접 확인).
- 그래서 state는 **Git에 올리지 않고**(민감 정보), 팀에서는 원격 저장소(S3 등)에 둔다 (03단계).

---

## Step 4. Variable, Output, tfvars

📄 `variables.tf`
```hcl
variable "greeting" {
  description = "파일에 쓸 인사말"
  type        = string
  default     = "hello"
}

variable "servers" {
  description = "서버 이름 목록"
  type        = list(string)
  default     = ["web1", "web2", "web3"]
}
```

📄 `outputs.tf`
```hcl
output "pet_name" {
  value = random_pet.server.id
}

output "hello_file" {
  value = local_file.hello.filename
}
```

📄 `main.tf`의 `local_file.hello`를 수정
```hcl
resource "local_file" "hello" {
  filename = "${path.module}/out/hello.txt"
  content  = "${var.greeting}, ${random_pet.server.id}!\n"
}
```

```bash
terraform plan                 # greeting이 기본값 hello라서 변경 없음
terraform apply -var 'greeting=안녕'
cat out/hello.txt
terraform output
terraform output -raw pet_name
```

이번엔 파일로 값을 넣는다.

📄 `terraform.tfvars`
```hcl
greeting = "hi"
```
```bash
terraform plan                            # "안녕" → "hi"로 바뀔 예정
terraform plan -var 'greeting=bonjour'    # 어떤 값이 이길까?
```

**변수 우선순위** (아래로 갈수록 강함)
1. `default`
2. 환경 변수 `TF_VAR_greeting`
3. `terraform.tfvars` → `*.auto.tfvars`
4. `-var`, `-var-file` 명령줄 옵션

> ❓ **content가 바뀌었는데 왜 `~`가 아니라 `-/+`일까?** `local_file`은 내용을 바꾸는 기능이 없어서 지우고 다시 만든다. 리소스마다 "제자리 변경 가능한 속성"과 "바꾸면 재생성되는 속성"이 다르다. plan의 `# forces replacement` 표시를 찾아보자.

```bash
terraform apply
```

---

## Step 5. count vs for_each ⭐

### 5-1. count로 만들기
📄 `main.tf`에 추가
```hcl
resource "local_file" "server_count" {
  count    = length(var.servers)
  filename = "${path.module}/out/count-${count.index}.txt"
  content  = "I am ${var.servers[count.index]}\n"
}
```
```bash
terraform apply
terraform state list | grep server_count
grep . out/count-*.txt
```
✅ 주소가 `local_file.server_count[0]`, `[1]`, `[2]`처럼 **번호**로 붙는다.

### 5-2. 중간 하나 빼기
```bash
terraform plan -var 'servers=["web1","web3"]'
```
✅ 예상 결과: `web2`만 지워지는 게 아니라
```
  # local_file.server_count[1] must be replaced     ← web2 → web3로 내용이 바뀜
  # local_file.server_count[2] will be destroyed    ← 3번째 자리가 사라짐
```
→ count는 **순서(번호)**로 리소스를 기억한다. 중간이 빠지면 뒤에 있는 것들이 한 칸씩 밀리면서 **멀쩡한 서버까지 재생성**된다. VM이었다면 사고다.

### 5-3. for_each로 바꾸기
📄 `main.tf`에 추가
```hcl
resource "local_file" "server_each" {
  for_each = toset(var.servers)
  filename = "${path.module}/out/each-${each.key}.txt"
  content  = "I am ${each.value}\n"
}
```
```bash
terraform apply
terraform state list | grep server_each
terraform plan -var 'servers=["web1","web3"]'
```
✅ 예상 결과: `server_count` 쪽은 5-2와 똑같이 재생성/삭제가 보이지만, `server_each`는 `local_file.server_each["web2"]`**만** 삭제된다. for_each는 **이름(키)**으로 기억한다.

> 💡 **규칙**: 똑같은 것 N개(이름이 의미 없음)는 `count`, 이름이 있는 것들은 `for_each`. 서버는 거의 항상 `for_each`다. 03단계에서 VM을 `for_each`로 만든다.

실험이 끝나면 `server_count` 블록은 지우고 apply 해서 정리한다.

---

## Step 6. 드리프트: 누가 몰래 바꿨다

```bash
rm out/each-web1.txt
terraform plan
```
✅ 예상 결과
```
  # local_file.server_each["web1"] will be created
```
→ plan은 실행할 때마다 **실제 상태를 다시 읽어서(refresh)** state와 비교한다. 누가 수동으로 지운 것을 알아채고 다시 만들려고 한다.

```bash
terraform apply     # 원상 복구
```

> 💡 실제 인프라에서는 "콘솔에서 누가 손으로 바꾼 것"이 드리프트다. 02단계에서 VM으로 다시 해본다.

---

## Step 7. 특정 리소스만 다시 만들기, console

```bash
terraform apply -replace='random_pet.server'
cat out/hello.txt
```
→ 이름이 바뀌고, 그 이름을 참조하는 `local_file.hello`도 같이 바뀐다 (의존성 전파).

```bash
terraform console
```
```hcl
> var.servers
> upper("web1")
> [for s in var.servers : "${s}.lab.local"]
> { for s in var.servers : s => length(s) }
> cidrhost("192.168.122.0/24", 10)
> exit
```
> 💡 `for` 표현식, `cidrhost`는 03단계에서 VM 여러 대의 IP를 계산할 때 쓴다.

---

## Step 8. 일부러 망가뜨리기: state 지우기 💥

```bash
cp terraform.tfstate terraform.tfstate.mybackup   # 복구용 백업 (.gitignore의 *.tfstate.* 에 걸림)
rm terraform.tfstate
terraform state list                          # 아무것도 없음
terraform plan
```
✅ 예상 결과: 파일들이 **멀쩡히 있는데도** 전부 새로 만들겠다고 한다 (`Plan: N to add`).
→ Terraform은 실제 세계를 "검색"하지 않는다. **state에 적힌 것만** 자기 것으로 안다. VM이었다면 같은 VM이 하나 더 생기거나, 이름이 겹쳐서 apply가 실패했을 것이다.

```bash
cp terraform.tfstate.mybackup terraform.tfstate   # 복구
terraform plan                                # No changes
```

> 💡 이미 존재하는 리소스를 state에 연결하는 방법은 `import` 블록(또는 `terraform import`)이다. 손으로 만든 인프라를 Terraform으로 가져올 때 쓴다.

### 문법 오류도 내보기
- `main.tf`에서 `}` 하나 지우기 → `terraform validate`
- `var.greting`처럼 오타 → `terraform plan`
- `type = number`인 변수에 문자열 넣기

에러 메시지가 **파일 이름과 줄 번호**를 알려주는 것을 확인하고 원복한다.

---

## Step 9. 정리

```bash
terraform destroy
ls out/          # 비어 있거나 폴더만 남음
terraform state list
```
✅ `Destroy complete! Resources: N destroyed.`

---

## ✅ 정리하며 확인할 것
- [ ] `plan`의 `+`, `-`, `~`, `-/+` 차이를 설명할 수 있다
- [ ] `.terraform/`, `.terraform.lock.hcl`, `terraform.tfstate` 중 커밋하는 것은 lock 파일뿐인 이유를 안다
- [ ] 서버 목록은 왜 `count`보다 `for_each`가 안전한지 설명할 수 있다
- [ ] state를 잃으면 어떤 일이 생기는지 안다

👉 다음: [02_terraform-vm](../02_terraform-vm/README.md)
