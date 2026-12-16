# 02_terraform-vm: Terraform으로 VM 1대 만들기

01에서 파일을 만들었다면, 이번엔 **진짜 VM**을 만든다. 내가 고른 베이스 환경의 provider로 Ubuntu VM 1대를 띄우고 SSH로 접속하는 것이 목표다.

> 🖥️ **환경별로 코드가 다르다.** guideline의 Step 2~4에서 🅰 / 🅱 / 🅲 중 내 환경 부분만 따라 하면 된다. 나머지 Step은 공통이다.

## 만들 구조
```
              terraform apply
노트북 ─────────────────────────▶ 🅰 libvirt  /  🅱 Proxmox API  /  🅲 AWS API
  │                                       │
  │                                       ▼
  │                              ┌──────────────────┐
  │                              │ tfa-vm1          │
  │                              │ Ubuntu 24.04     │
  │                              │ + cloud-init     │  ← SSH 공개 키, 호스트 이름 주입
  │                              └──────────────────┘
  └── ssh -i ~/.ssh/tfa_lab ubuntu@<IP> ──────┘
```

| 환경 | 만들어지는 리소스 |
|---|---|
| 🅰 노트북 | 베이스 이미지 볼륨, VM 디스크 볼륨(베이스를 복제), cloud-init ISO, 도메인(VM) |
| 🅱 Proxmox | 클라우드 이미지 다운로드(스토리지), VM (cloud-init 드라이브 포함) |
| 🅲 AWS | VPC, 서브넷, 인터넷 게이트웨이, 라우팅 테이블, 보안 그룹, 키 페어, EC2 |

## 학습 키워드
Provider 인증 · cloud-init · `templatefile` · data source · `sensitive` 변수 · `~` 변경 vs `-/+` 재생성 · `-refresh-only` 드리프트

## 체크리스트
- [ ] provider 설정과 인증 (🅰 `qemu:///system` / 🅱 API 토큰 / 🅲 AWS 프로필)
- [ ] Ubuntu cloud image로 VM 1대 생성 (`tfa-vm1`)
- [ ] output으로 IP 출력, `ssh -i ~/.ssh/tfa_lab ubuntu@<IP>` 접속
- [ ] VM 안에서 `cloud-init status --wait`, 호스트 이름, 디스크 크기 확인
- [ ] 스펙(메모리 / 인스턴스 타입) 변경 → plan이 `~`인지 `-/+`인지 확인
- [ ] 이름이나 이미지 변경 → 재생성(`forces replacement`) 확인
- [ ] 콘솔/virsh에서 수동 변경 → `terraform plan -refresh-only`로 드리프트 감지
- [ ] 일부러 망가뜨리기: 잘못된 토큰/프로필, 없는 SSH 키 경로
- [ ] `terraform destroy` 후 남은 리소스 없는지 환경별로 확인

## 최종 파일 구조
```
02_terraform-vm/
├── README.md
├── guideline.md
├── versions.tf                ← provider 버전 (환경별)
├── provider.tf                ← provider 설정 (환경별)
├── variables.tf
├── main.tf                    ← VM 리소스 (환경별)
├── outputs.tf
├── cloud-init.yaml            ← 🅰 user-data 템플릿 (🅲도 선택 사용)
├── terraform.tfvars           ← 내 환경 값 (gitignore)
└── terraform.tfvars.example   ← 값 없이 키만 적어둔 예시 (커밋)
```

## 필요한 것
- 루트 README의 **0단계 + 내 환경(🅰/🅱/🅲) 준비** 완료
- SSH 키 `~/.ssh/tfa_lab`

## 정리
```bash
terraform destroy
```
🅲 AWS는 **실습이 끝나면 바로** destroy 한다.

👉 자세한 내용은 [guideline.md](guideline.md)
