# T06 · 회사 AWS 계정으로 옮기기

**시작 조건** — [로컬 통합 실습](../../01_Ansible/06_End_to_End/guideline.md)을 마치고 회사에서 사용할 계정과 실습 범위를 안내받았다. 계정을 기다리는 동안에는 아래 대응표와 필요한 정보만 정리해 둔다.

| 로컬에서 쓴 것 | AWS에서 먼저 확인할 것 |
| --- | --- |
| libvirt의 `default` 네트워크 | 사용할 기존 VPC와 서브넷, 라우팅, 보안 그룹 |
| qcow2 원본과 변경 디스크 | 리전별 AMI와 EBS 루트 볼륨의 종료 시 삭제 설정 |
| `lab-web01` 도메인 | 허용된 EC2 유형과 필수 태그 |
| cloud-init과 전용 키 | 승인된 로그인 방식과 이미지의 기본 사용자 |
| 로컬 state | 회사 표준 백엔드, 접근 권한, 잠금과 프로젝트별 경로 |

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. `cat >`는 같은 이름의 파일을 교체한다. 수정본은 먼저 백업하고 EOF 줄까지 복사한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/06_AWS/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/00_Terraform/06_AWS/lab"
```

## 1. 계정과 접속 환경 확인

회사에서 지정한 인증 방식을 사용한다. [IAM Identity Center](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sso.html)를 쓴다면 AWS CLI v2에서 다음처럼 진행한다. `company-lab`은 예시 프로필이다. 기존 프로필이 있으면 첫 줄은 생략한다.

```bash
aws configure sso --profile company-lab
aws sso login --profile company-lab
export AWS_PROFILE=company-lab
aws sts get-caller-identity
aws configure list
```

[현재 호출자](https://docs.aws.amazon.com/cli/latest/reference/sts/get-caller-identity.html)의 계정 ID와 역할, 대상 리전을 회사 안내와 대조한다. 값이 다르면 중단하고 프로필과 환경 변수 우선순위를 확인한다. 회사 식별자, 토큰, 개인키는 코드와 실습 기록에서 제외한다.

## 2. 계획까지만 검토하기

이 세션의 새 `lab/`에서 작업한다. 회사가 지정한 실행 환경이 있다면 그 환경을 사용한다. 로컬 KVM state와 공유하지 않는다.

1. `versions.tf`에 [hashicorp/aws 공급자](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)와 회사의 버전 제약, 백엔드를 설정한다. `provider "aws"`에 리전과 `allowed_account_ids`를 지정한다.
2. 먼저 `data "aws_caller_identity"`로 계정을 확인한다. 기존 서브넷과 보안 그룹은 ID로 조회하는 데이터 소스로 참조한다. 공용 자원을 새 리소스로 선언하지 않는다.
3. 허용된 AMI, 인스턴스 유형, 서브넷, 보안 그룹, 필수 태그를 입력으로 받는 `aws_instance` 한 대를 설계한다. 출력에는 인스턴스 ID와 사설 IP를 둔다. A04 역할을 그대로 쓰려면 Ubuntu, Python 3, 패키지 저장소 접근, 권한 상승 방법을 확인한다.
4. `terraform init`, `terraform fmt`, `terraform validate`, `terraform plan` 순으로 실행한다. 실제 대상 계정과 리전, 추가·수정·삭제 수를 적는다. 별도 NAT 게이트웨이, 공인 IP, 예상하지 않은 볼륨이나 공유 자원 변경이 없는지 확인한다.

### 기존 네트워크에 연결하는 예제

`versions.tf`에 회사 표준 백엔드와 공급자 요구 사항을 설정한 뒤 아래 파일을 추가한다. 공급자 설정은 한 번만 선언한다. 입력은 승인된 실행 환경에서 전달한다. 이 예제는 AMI에 접속 수단이 준비되어 있다고 가정한다. 별도 키 페어나 인스턴스 프로파일이 필요하면 계획 전에 회사 설정을 반영한다.

기존 S3 백엔드와 AWS 공급자 6.x를 사용하는 경우의 예시다. 회사 설정에 맞춰 조정한다. 설정 파일에는 기존 bucket, 실습 전용 key, region 등을 지정한다. 태그 입력 형식은 `{"Name":"iac-lab"}`이다. 계정이 일치해야 진행한다. 종료까지 이 셸을 유지한다.

```bash
cat > versions.tf <<'EOF'
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  backend "s3" {}
}
EOF
read -rp '승인된 백엔드 설정 파일 절대 경로 > ' BACKEND
read -rp '승인 계정 ID > ' TF_VAR_account_id
read -rp '리전 > ' TF_VAR_region
read -rp 'AMI ID > ' TF_VAR_ami_id
read -rp '인스턴스 유형 > ' TF_VAR_instance_type
read -rp '서브넷 ID > ' TF_VAR_subnet_id
read -rp '보안 그룹 ID > ' TF_VAR_security_group_id
read -rp '필수 태그 JSON > ' TF_VAR_tags
export TF_VAR_account_id TF_VAR_region TF_VAR_ami_id TF_VAR_instance_type
export TF_VAR_subnet_id TF_VAR_security_group_id TF_VAR_tags
export AWS_REGION="$TF_VAR_region"
aws sts get-caller-identity --query Account --output text
```

`main.tf`

```bash
cat > main.tf <<'EOF'
variable "account_id" { type = string }
variable "region" { type = string }
variable "ami_id" { type = string }
variable "instance_type" { type = string }
variable "subnet_id" { type = string }
variable "security_group_id" { type = string }
variable "tags" { type = map(string) }

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]
}

data "aws_caller_identity" "current" {}
data "aws_subnet" "lab" { id = var.subnet_id }
data "aws_security_group" "lab" { id = var.security_group_id }

resource "aws_instance" "web" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = data.aws_subnet.lab.id
  vpc_security_group_ids      = [data.aws_security_group.lab.id]
  associate_public_ip_address = false
  tags                        = var.tags
  lifecycle {
    precondition {
      condition     = data.aws_subnet.lab.vpc_id == data.aws_security_group.lab.vpc_id
      error_message = "서브넷과 보안 그룹의 VPC를 확인하세요."
    }
  }
}

output "account_id" { value = data.aws_caller_identity.current.account_id }
output "instance_id" { value = aws_instance.web.id }
output "private_ip" { value = aws_instance.web.private_ip }
EOF
```

초기화 후 기존 관리 자원이 보이면 백엔드 경로부터 다시 확인한다.

```bash
terraform init -backend-config="$BACKEND"
terraform fmt
terraform validate
terraform workspace show
terraform state list
terraform plan
```

**여기까지가 계획 실습이다.** 실습 권한이 조회로 한정된 경우에는 허용된 조회까지만 수행한다. 접속 방식, 비용 한도, 삭제 권한이 불분명하면 생성 전에 회사 담당자와 확인한다.

## 3. 자원 생성이 허용된 경우

- 사용할 시간과 정리 시각을 먼저 정한다. 무료 사용 가능 여부를 가정하지 않는다. [보안 그룹](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html)은 회사가 지정한 접속 경로와 범위로 제한하고 SSH를 인터넷 전체에 열지 않는다.
- 승인된 절차로 계획을 적용한다. `terraform output`에서 접속 대상을 확인하고 [A07](../../01_Ansible/07_AWS/guideline.md)로 바로 이동한다.
- A07을 이어 할 수 없으면 이 작업 폴더에서 `terraform plan -destroy`로 대상 확인 후 회사 절차에 따라 정리한다. [인스턴스를 중지해도](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-instance-lifecycle.html) 보관 중인 스토리지 비용이 남을 수 있다.

직접 생성이 승인된 경우에만 실행하고 A07로 이어간다.

```bash
terraform apply
terraform output instance_id
terraform output -raw private_ip
echo
```

**완료 기준** — 계획에서 회사 소유의 기존 자원과 이번에 생성할 자원을 구분하고, 생성한 경우 A07의 정리까지 마친다.

---

[← M05 · 장애 복구와 재구축](../../02_MultiVM/05_Recovery/guideline.md) · [전체 로드맵](../../README.md) · [A07 · AWS에서 역할 재사용 →](../../01_Ansible/07_AWS/guideline.md)
