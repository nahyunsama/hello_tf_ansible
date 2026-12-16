# 04_ansible-basics: Ansible 기초

03에서 Terraform이 VM 3대와 인벤토리 파일을 만들어줬다. 이제 그 VM **안쪽**을 Ansible로 설정한다.

> 🖥️ **환경 무관**: SSH만 되면 🅰 🅱 🅲 모두 똑같다. 인벤토리는 `../03_terraform-multi-vm/generated/hosts.ini`를 그대로 쓴다.

## 만들 구조
```
노트북 (Ansible 컨트롤 노드)
  │  ansible.cfg ─▶ inventory = ../03_terraform-multi-vm/generated/hosts.ini
  │
  ├── SSH ──▶ lb1   ┐
  ├── SSH ──▶ web1  ├─ Python 모듈을 보내서 실행하고, 결과(JSON)를 받아온다
  └── SSH ──▶ web2  ┘   (서버에 에이전트 설치 불필요)
```

| 용어 | 뜻 |
|---|---|
| Inventory | 관리할 서버 목록 + 그룹 + 변수 |
| Module | 한 가지 일을 하는 단위 (`apt`, `copy`, `service` ...) |
| Task | 모듈 하나를 어떤 인자로 실행할지 |
| Play | "어떤 호스트에" + "어떤 task들을" |
| Playbook | Play들을 모아둔 YAML 파일 |
| Fact | Ansible이 서버에서 자동으로 수집한 정보 (OS, IP, CPU ...) |

## 학습 키워드
ansible.cfg · Inventory · ad-hoc · Module · `become` · 멱등성(`changed` vs `ok`) · Playbook · `--check --diff` · `--limit` · Facts · group_vars / host_vars · loop · when · register

## 체크리스트
- [ ] `ansible.cfg`로 인벤토리, 기본 옵션 설정
- [ ] `ansible-inventory --graph`, `ansible all -m ping`
- [ ] ad-hoc: `command`, `apt`(become), `setup`(facts) 실행
- [ ] 같은 명령을 두 번 실행해서 `changed` → `ok` 확인 (멱등성)
- [ ] `shell: apt-get install`은 왜 항상 `changed`인지
- [ ] 첫 playbook (`site.yml`): 패키지, 사용자, 파일, 서비스
- [ ] `--check --diff`로 미리 보기, `--limit`, `-v`
- [ ] group_vars / host_vars로 그룹마다 다른 값
- [ ] loop, when, register + debug
- [ ] 일부러 망가뜨리기: VM 하나를 끈 상태로 실행(UNREACHABLE), YAML 들여쓰기 오류

## 최종 파일 구조
```
04_ansible-basics/
├── README.md
├── guideline.md
├── ansible.cfg
├── site.yml             ← 첫 playbook
├── facts.yml            ← facts, register, when 실험
├── group_vars/
│   ├── all.yml
│   └── web.yml
└── host_vars/
    └── web1.yml
```

## 필요한 것
- 03의 VM 3대가 켜져 있고 `generated/hosts.ini`가 있어야 한다
- 🅲 AWS는 다음 날 다시 하면 IP가 바뀐다 → 03에서 `terraform apply` 한 번 하면 인벤토리도 갱신된다

## 사용법
```bash
cd ~/program/hello_tf_ansible/04_ansible-basics
ansible all -m ping
ansible-playbook site.yml --check --diff
ansible-playbook site.yml
```

👉 자세한 내용은 [guideline.md](guideline.md)
