# 03_terraform-multi-vm: VM 여러 대 + 모듈 + 인벤토리 생성

02에서 VM 1대를 만들었다. 이번엔 **역할이 있는 VM 3대**(`lb1`, `web1`, `web2`)를 만들고, VM 코드를 **모듈**로 묶고, Ansible이 바로 쓸 수 있는 **인벤토리 파일을 Terraform이 자동으로 만들게** 한다.

> 🖥️ 공유 리소스(이미지, 네트워크)와 모듈 내부는 환경별로 다르고, `for_each`, 모듈 호출, 인벤토리 생성은 **모든 환경이 같다.**

## 만들 구조
```
terraform.tfvars                         Terraform                          결과
┌────────────────────┐      ┌───────────────────────────────┐
│ vms = {            │      │ 공유 리소스 (이미지/네트워크)     │
│   lb1  = {lb}      │─────▶│ module "vm" (for_each = vms)  │──▶  tfa-lb1, tfa-web1, tfa-web2
│   web1 = {web}     │      │   └ modules/vm/  (VM 1대 정의) │
│   web2 = {web}     │      │ local_file "inventory"        │──▶  generated/hosts.ini
│ }                  │      └───────────────────────────────┘          │
└────────────────────┘                                                 ▼
                                                              04, 05 Ansible이 사용
```

`generated/hosts.ini` 예시
```ini
[lb]
lb1 ansible_host=192.168.122.11 private_ip=192.168.122.11

[web]
web1 ansible_host=192.168.122.12 private_ip=192.168.122.12
web2 ansible_host=192.168.122.13 private_ip=192.168.122.13
```

## 학습 키워드
map(object) 변수 · `optional()` · for_each · locals · Module (input/output) · `moved` 블록 · `templatefile` · `%{ for }` 템플릿 문법 · 원격 state (S3 + `use_lockfile`)

## 체크리스트
- [ ] map(object) 변수로 VM 목록 정의 (`role`, `cpu`, `memory_mb` ...)
- [ ] VM 1대 코드를 `modules/vm`으로 분리, 루트에서 `for_each`로 3번 호출
- [ ] `templatefile`로 역할(role)별 그룹이 있는 Ansible 인벤토리 생성
- [ ] `ssh` 3대 모두 접속 확인
- [ ] `web3` 추가 → 인벤토리에 자동 반영, `web3` 삭제 → 다른 VM은 그대로인지 확인
- [ ] 모듈 이름을 바꾸면 전부 재생성되는 것을 plan으로 확인 → `moved` 블록으로 해결
- [ ] (🅲 AWS) S3 backend + `use_lockfile`로 원격 state, 두 터미널 동시 apply → 락 확인
- [ ] (🅰 🅱) 원격 state는 개념만: 팀에서 왜 필요한지, 사내 GitLab HTTP backend 같은 선택지

## 최종 파일 구조
```
03_terraform-multi-vm/
├── README.md
├── guideline.md
├── versions.tf
├── provider.tf
├── variables.tf
├── terraform.tfvars          ← VM 목록 + 환경 값 (gitignore)
├── shared.tf                 ← 🅰 베이스 이미지 / 🅱 이미지 다운로드 / 🅲 VPC·SG·키·AMI
├── main.tf                   ← module "vm" 호출 (for_each)
├── inventory.tf              ← 인벤토리 생성
├── inventory.tftpl           ← 인벤토리 템플릿
├── outputs.tf
├── modules/
│   └── vm/
│       ├── variables.tf
│       ├── main.tf           ← VM 1대 (환경별)
│       ├── outputs.tf
│       └── cloud-init.yaml   ← 🅰만
└── generated/
    └── hosts.ini             ← apply하면 생김 (gitignore)
```

## ⚠️ 이 VM들은 04, 05에서 계속 쓴다
- 🅰 🅱: 실습이 끝나도 destroy 하지 않고 둔다. (🅰 노트북을 껐다 켜면 `virsh -c qemu:///system start tfa-<name>`)
- 🅲 AWS: **그날 끝나면 destroy**, 다음 날 `terraform apply` 한 번이면 다시 생긴다. 공인 IP가 바뀌어도 인벤토리가 자동으로 다시 만들어진다.
- 06단계로 넘어갈 때 이 폴더에서 `terraform destroy` 한다.

👉 자세한 내용은 [guideline.md](guideline.md)
