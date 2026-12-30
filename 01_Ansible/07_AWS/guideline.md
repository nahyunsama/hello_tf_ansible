# A07 · AWS에서 같은 역할 검증하기

**시작 조건** — [T06](../../00_Terraform/06_AWS/guideline.md)에서 생성한 실습 대상과 승인된 접속 경로가 있다. 계획까지만 진행했다면 아래 환경별 차이를 정리하고 세션을 마친다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
```

## 1. 실행 대상을 분리하기

[A04](../04_Roles/guideline.md)의 `site.yml`과 `roles/web/`을 재사용한다. A01의 공통 작업 폴더에 `inventory-aws.ini`를 새로 만들고 KVM용 `inventory.ini`는 보존한다.

- 인벤토리 그룹은 `web`, 별칭은 `aws_web01`로 둔다. T06의 사설 주소와 회사가 지정한 사용자 및 연결 방법을 반영한다. 로컬 실습의 개인키를 AWS용으로 가정하지 않는다.
- 기존 VPN 또는 승인된 제어 노드에서 SSH가 가능한 구성을 기준으로 한다. 회사가 SSM 전용 연결을 사용한다면 해당 방식에 필요한 연결 플러그인, 권한, 회사 실행 환경을 먼저 확인한다. SSH 포트를 임의로 열지 않는다.
- Ubuntu가 아닌 AMI에서는 A02의 배포판 검사와 `apt`, Nginx 경로를 다시 설계해야 한다. 먼저 facts로 호환성을 판별한다.

SSH 에이전트에 승인된 키가 등록된 Ubuntu 환경의 `inventory-aws.ini` 예제다. 아래 문서용 주소를 T06의 `terraform output -raw private_ip` 결과로 교체하고 사용자도 확인한다.

```ini
[web]
aws_web01 ansible_host=192.0.2.10 ansible_user=ubuntu
```

```bash
read -rp 'T06 사설 IPv4 > ' AWS_IP
printf '[web]\naws_web01 ansible_host=%s ansible_user=ubuntu\n' "${AWS_IP:?주소 확인}" > inventory-aws.ini
cat inventory-aws.ini
ssh "ubuntu@$AWS_IP" 'cloud-init status --wait && hostname && sudo -n true'
ansible-inventory -i inventory-aws.ini --graph
ansible -i inventory-aws.ini web --list-hosts
ansible -i inventory-aws.ini aws_web01 -m ansible.builtin.ping
ansible -i inventory-aws.ini aws_web01 -m ansible.builtin.setup -a 'filter=ansible_distribution*'
```

출력이 root인지 확인한다.

```bash
ssh-add -l
ansible -i inventory-aws.ini aws_web01 -b -m ansible.builtin.command -a 'id -un'
```

## 2. 한 대로 한정해 배포하기

대상 수가 하나이고, 인스턴스 ID와 주소가 T06의 결과와 일치하며 패키지 설치와 서비스 실행이 허용됐는지 확인한다. 새 서버에서 check 모드는 설치 후 작업을 완전히 예측하지 못할 수 있다.

```bash
ansible-playbook -i inventory-aws.ini site.yml --limit aws_web01 --syntax-check
ansible-playbook -i inventory-aws.ini site.yml --limit aws_web01 -e web_environment=aws
ansible-playbook -i inventory-aws.ini site.yml --limit aws_web01 -e web_environment=aws
ansible -i inventory-aws.ini aws_web01 -m ansible.builtin.uri \
  -a 'url=http://127.0.0.1/ return_content=true status_code=200'
```

마지막 요청은 게스트 내부에서 수행한다. HTTP 200과 `aws_web01 ready`, 응답 헤더 `X-Lab-Environment`의 값 `aws`를 확인한다. 실제 배포 두 번째 결과에서 `changed=0`인지 본다.

## 3. 성공 여부와 관계없이 정리하기

1. T06에서 사용한 Terraform 작업 폴더와 동일한 백엔드, 계정, 리전을 다시 확인한다. 생성한 인스턴스 ID와 태그를 대조한다.
2. `terraform state list`, `terraform plan -destroy`에서 실습 소유의 자원만 제거되는지 확인한다. 회사에서 지정한 절차로 삭제한다. 직접 실행하는 환경이라면 `terraform destroy`의 최종 계획도 확인한다.
3. [EC2 종료 후](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/terminating-instances.html) 실습 인스턴스의 종료 상태와 별도 EBS 볼륨, 스냅샷, 할당된 공인 주소 등 남은 과금 자원을 확인한다. 공유 자원은 유지한다. 삭제 권한이 없거나 실패하면 담당자에게 대상과 상태를 즉시 알린다.
4. 임시 인벤토리에서 만료된 주소를 제거한다. 로컬과 AWS에서 공통으로 쓴 역할, 바뀐 연결 설정, 정리 결과를 기록한다.

T06 셸에서 실행한다. 마지막 결과는 terminated다.

```bash
cd "$ROOT/00_Terraform/06_AWS/lab"
aws sts get-caller-identity
terraform workspace show
instance=$(terraform output -raw instance_id)
terraform state list
terraform plan -destroy
# 승인된 직접 삭제 환경에서 대상 확인 후 실행
terraform destroy
terraform state list
aws ec2 wait instance-terminated --instance-ids "${instance:?ID 확인}"
aws ec2 describe-instances --instance-ids "$instance" --query 'Reservations[].Instances[].State.Name'
```

**완료 기준** — 역할을 재사용한 근거와 환경에 따라 달라진 부분을 설명하고 실습용 과금 자원이 남지 않았는지 확인했다.

---

[← T06 · 회사 AWS 환경](../../00_Terraform/06_AWS/guideline.md) · [전체 로드맵](../../README.md)
