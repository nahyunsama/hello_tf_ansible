# 06_tf-ansible-pipeline: Terraform → Ansible 파이프라인 ⭐

지금까지는 Terraform 폴더(03)와 Ansible 폴더(04, 05)를 오가며 따로 실행했다. 이번엔 둘을 하나로 묶어서 **명령 한 번(`make up`)으로 "빈 상태 → VM 생성 → 설정 → 서비스 확인"까지** 끝낸다. 그리고 그걸 지웠다가 다시 만들어도 똑같이 나오는지 확인한다.

> 🖥️ Terraform 부분은 03의 코드를 복사해서 쓰고(환경별), Ansible 부분은 05의 role을 복사해서 쓴다(환경 무관).

## 만들 구조
```
              make up
                │
   ┌────────────┴─────────────┐
   ▼                          ▼
terraform apply          ansible-playbook site.yml
 (VM 3대 + 인벤토리)        ├ 0) SSH 열릴 때까지 대기, cloud-init 완료 대기
                           ├ 1) common  (all)
                           ├ 2) web     (web1, web2)
                           ├ 3) lb      (lb1: nginx upstream ← groups['web'])
                           └ 4) 검증    (LB로 요청해서 200 OK)

브라우저 ──▶ lb1:80 ──┬──▶ web1:80   "Hello from web1"
                     └──▶ web2:80   "Hello from web2"   (번갈아 응답)
```

🅲 AWS 보안 그룹
| 대상 | 허용 |
|---|---|
| 모든 VM | 22 ← 내 IP |
| lb1 | 80 ← 내 IP |
| web1, web2 | 80 ← **lb 보안 그룹에서만** (내 IP에서 web으로 직접 접속 불가) |

## 학습 키워드
엔드투엔드 자동화 · Makefile · `wait_for_connection` · `uri` 모듈로 검증 · `hostvars` / `groups` · `serial` 롤링 업데이트 · 보안 그룹 참조 · `-replace` · Dynamic Inventory

## 체크리스트
- [ ] 03의 VM을 destroy (깨끗한 상태에서 시작)
- [ ] 03의 Terraform 코드 복사 + `lb` / `web` 역할별 설정 (🅲 보안 그룹 분리)
- [ ] 05의 `common`, `web` role 복사 + `lb` role 새로 만들기 (`groups['web']`로 upstream 생성)
- [ ] playbook 맨 앞에 `wait_for_connection` + `cloud-init status --wait`
- [ ] playbook 맨 끝에 `uri` 모듈로 LB 응답 검증
- [ ] `Makefile`: `make up`, `make down`, `make ansible`, `make check`
- [ ] `make up` 한 번으로 끝까지 성공
- [ ] `curl` 반복으로 web1, web2 번갈아 응답 확인
- [ ] web 하나의 nginx를 멈춰도 LB가 나머지로 보내는지 확인
- [ ] `serial: 1`로 web 서버를 한 대씩 업데이트, 그동안 curl 루프에서 끊김 확인
- [ ] `terraform apply -replace`로 web2만 새로 만들고 `make ansible`로 다시 맞추기
- [ ] `make down && make up`으로 처음부터 재현
- [ ] (보너스) Dynamic Inventory: 🅱 `community.proxmox.proxmox`, 🅲 `amazon.aws.aws_ec2`
- [ ] (보너스) Terraform에서 Ansible을 직접 부르는 방식(`local-exec`)과 비교

## 최종 파일 구조
```
06_tf-ansible-pipeline/
├── README.md
├── guideline.md
├── Makefile
├── terraform/               ← 03에서 복사 후 수정
│   ├── *.tf, inventory.tftpl, terraform.tfvars
│   ├── modules/vm/
│   └── generated/hosts.ini
└── ansible/                 ← 05에서 복사 후 수정
    ├── ansible.cfg          ← inventory = ../terraform/generated/hosts.ini
    ├── site.yml
    ├── group_vars/
    └── roles/
        ├── common/
        ├── web/
        └── lb/              ← 새로 작성
```

## 사용법
```bash
cd ~/program/hello_tf_ansible/06_tf-ansible-pipeline
make up         # 전부 만들기
make check      # LB로 10번 요청
make ansible    # 설정만 다시
make down       # 전부 지우기
```

> ⚠️ 🅲 AWS는 실습 끝나면 `make down`. 다음에 `make up` 하면 몇 분 만에 똑같이 돌아온다. **이게 바로 이 단계의 목표다.**

👉 자세한 내용은 [guideline.md](guideline.md)
