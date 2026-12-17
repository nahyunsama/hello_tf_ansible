# 06_tf-ansible-pipeline: Terraform → Ansible 파이프라인 ⭐

지금까지는 Terraform 폴더(03)와 Ansible 폴더(04, 05)를 오가며 따로 실행했다. 이번엔 둘을 하나로 묶어서 **명령 한 번(`make up`)으로 "빈 상태 → VM 생성 → 설정 → 서비스 확인"까지** 끝낸다. 그리고 그걸 지웠다가 다시 만들어도 똑같이 나오는지 확인한다.

> 🖥️ Terraform 부분은 03의 코드를 복사해서 쓰고(환경별), Ansible 부분은 05의 role을 복사해서 쓴다(환경 무관).

> 새로 배우는 문법은 많지 않다. **지금까지 만든 조각을 이어 붙이고**, "처음부터 다시 만들어도 똑같이 되는가"를 확인하는 단계다.
> 막히면 03, 05 가이드로 돌아가서 해당 부분을 다시 보자.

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

---

## 0. 시작 전에

### Terraform과 Ansible의 경계
```
Terraform이 책임지는 것                    Ansible이 책임지는 것
─────────────────────────                ─────────────────────────
VM이 존재한다                              패키지가 설치돼 있다
CPU/메모리/디스크                           설정 파일 내용
네트워크, 방화벽(보안 그룹)                  서비스가 실행 중이다
SSH 키가 심어져 있다 (cloud-init)           앱이 배포돼 있다
                    ── 인벤토리 파일(hosts.ini)이 연결 고리 ──
```
> 💡 경계가 애매할 때의 기준: "VM을 다시 만들면 같이 사라지는 것인가?" → 그렇다면 Ansible 쪽.

### 깨끗한 상태로 시작
```bash
cd ~/program/hello_tf_ansible/03_terraform-multi-vm
terraform destroy
cd ~/program/hello_tf_ansible/06_tf-ansible-pipeline
```

---

## Step 1. Terraform 준비 (03에서 복사)

```bash
mkdir -p terraform
cp -r ../03_terraform-multi-vm/{*.tf,inventory.tftpl,terraform.tfvars,modules} terraform/
rm -f terraform/backend.tf      # 🅲: 이 폴더는 state 경로(key)를 다르게 써야 한다 (아래 참고)
cd terraform
terraform init
```
> 🅲 원격 state를 쓰려면 `backend.tf`를 다시 만들고 `key = "06_tf-ansible-pipeline/terraform.tfstate"`로 바꾼다. **같은 key를 쓰면 03의 state를 덮어쓴다.**

📄 `terraform.tfvars`의 `vms`는 03과 같다 (`lb1`, `web1`, `web2`). 03에서 `moved`로 이름을 바꿨다면 복사한 `main.tf`의 `moved` 블록은 지워도 된다 (새 state이므로).

### 🅲 AWS: 보안 그룹을 역할별로 나누기 ⭐
03에서는 모든 VM이 같은 보안 그룹(22, 80 ← 내 IP)이었다. 이번엔 **web은 LB를 통해서만** 접근하게 바꾼다.

📄 `shared.tf`의 `aws_security_group.ssh`에서 80 규칙을 지우고, 아래를 추가
```hcl
resource "aws_security_group" "lb" {
  name   = "tfa-lb"
  vpc_id = aws_vpc.lab.id

  ingress {
    description = "HTTP from my IP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }
}

resource "aws_security_group" "web" {
  name   = "tfa-web"
  vpc_id = aws_vpc.lab.id

  ingress {
    description     = "HTTP from LB only"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.lb.id]   # IP가 아니라 "보안 그룹"을 허용
  }
}

locals {
  role_security_groups = {
    lb  = [aws_security_group.ssh.id, aws_security_group.lb.id]
    web = [aws_security_group.ssh.id, aws_security_group.web.id]
  }
}
```
📄 `main.tf`의 모듈 호출에서
```hcl
  security_group_ids = local.role_security_groups[each.value.role]
```
> 💡 **보안 그룹 참조**: web 보안 그룹은 "lb 보안 그룹이 붙은 인스턴스에서 오는 트래픽"을 허용한다. LB의 IP가 바뀌어도, LB가 여러 대가 돼도 규칙을 안 고쳐도 된다.
> 💡 web으로 가는 요청은 LB의 **사설 IP**에서 출발한다. 그래서 nginx upstream에는 web의 `private_ip`를 써야 한다 (Step 2).

### apply는 아직 안 한다
Step 4에서 `make up`으로 한 번에 한다. 문법만 확인한다.
```bash
terraform validate
terraform plan | tail -3
cd ..
```

---

## Step 2. Ansible 준비 (05에서 복사 + lb role)

```bash
mkdir -p ansible
cp -r ../05_ansible-roles/{roles,group_vars,host_vars} ansible/
cp ../05_ansible-roles/ansible.cfg ansible/
```
> vault를 그대로 쓰려면 `.vault_pass`도 복사한다. 이번 실습에 필요 없으면 `group_vars/all/vault.yml`, `app_api_token` 관련 부분과 `web` role의 `secret` task를 지운다.

📄 `ansible/ansible.cfg`의 inventory 경로만 바꾼다
```ini
inventory = ../terraform/generated/hosts.ini
```

### lb role
```bash
cd ansible
ansible-galaxy role init roles/lb
```

📄 `roles/lb/defaults/main.yml`
```yaml
lb_port: 80
lb_backend_group: web
lb_backend_port: 80
```

📄 `roles/lb/templates/lb.conf.j2`
```jinja
# {{ ansible_managed }}
upstream web_backend {
{% for h in groups[lb_backend_group] %}
    server {{ hostvars[h]['private_ip'] }}:{{ lb_backend_port }} max_fails=2 fail_timeout=10s;  # {{ h }}
{% endfor %}
}

server {
    listen {{ lb_port }} default_server;
    server_name _;

    location / {
        proxy_pass http://web_backend;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_next_upstream error timeout http_502 http_503;
        proxy_connect_timeout 2s;
        add_header X-Upstream $upstream_addr always;
    }

    location = /lb-health {
        default_type text/plain;
        return 200 "lb ok\n";
    }
}
```
- `groups['web']`: 인벤토리의 web 그룹 호스트 이름 목록 → **web 서버가 늘면 upstream도 자동으로 는다**
- `hostvars[h]['private_ip']`: 다른 호스트의 변수 (03 인벤토리에서 넣어둔 값)
- `X-Upstream` 헤더: 어느 web으로 갔는지 응답에서 확인하는 용도

📄 `roles/lb/tasks/main.yml`
```yaml
- name: nginx 설치
  ansible.builtin.apt:
    name: nginx
    state: present
    update_cache: true
    cache_valid_time: 3600

- name: 기본 사이트 비활성화
  ansible.builtin.file:
    path: /etc/nginx/sites-enabled/default
    state: absent
  notify: nginx config changed

- name: LB 설정
  ansible.builtin.template:
    src: lb.conf.j2
    dest: /etc/nginx/sites-available/lb.conf
    owner: root
    group: root
    mode: "0644"
  notify: nginx config changed

- name: LB 설정 활성화
  ansible.builtin.file:
    src: /etc/nginx/sites-available/lb.conf
    dest: /etc/nginx/sites-enabled/lb.conf
    state: link
  notify: nginx config changed

- name: nginx 실행 + 자동 시작
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
```

📄 `roles/lb/handlers/main.yml`: `roles/web/handlers/main.yml`과 같은 내용 (복사)
```bash
cp roles/web/handlers/main.yml roles/lb/handlers/main.yml
cd ..
```

---

## Step 3. 파이프라인용 playbook

📄 `ansible/site.yml`
```yaml
# 0) 막 만들어진 VM이 준비될 때까지 기다린다
- name: VM 준비 대기
  hosts: all
  gather_facts: false
  tasks:
    - name: SSH 접속될 때까지 대기
      ansible.builtin.wait_for_connection:
        timeout: 300

    - name: cloud-init 완료 대기 (apt 락 충돌 방지)
      ansible.builtin.command: cloud-init status --wait
      changed_when: false

# 1) 공통
- name: 공통 설정
  hosts: all
  become: true
  roles:
    - common

# 2) 웹 서버
- name: 웹 서버
  hosts: web
  become: true
  roles:
    - web

# 3) 로드밸런서 (web 다음에! 백엔드가 준비된 뒤에 트래픽을 보낸다)
- name: 로드밸런서
  hosts: lb
  become: true
  roles:
    - lb

# 4) 검증: 노트북에서 LB로 요청
- name: 서비스 검증
  hosts: lb
  gather_facts: false
  tasks:
    - name: LB를 통해 200 OK가 오는지
      ansible.builtin.uri:
        url: "http://{{ ansible_host }}/"
        return_content: true
      register: res
      delegate_to: localhost
      retries: 5
      delay: 3
      until: res.status == 200

    - name: 응답한 서버
      ansible.builtin.debug:
        msg: "{{ res.content | regex_search('Hello from \\S+') }}"
```
- `gather_facts: false` (0번 play): 접속도 안 되는 상태에서 facts를 모으려다 실패하지 않게
- `wait_for_connection`: SSH가 열릴 때까지 재시도
- `delegate_to: localhost`: 이 task만 **노트북에서** 실행 → 진짜 사용자 입장에서 검증

---

## Step 4. Makefile

📄 `Makefile` (⚠️ 명령 줄 앞은 **탭**이어야 한다. 스페이스면 `missing separator` 에러)
```makefile
TF      := terraform -chdir=terraform
ANSIBLE := cd ansible && ansible-playbook

.PHONY: up down infra ansible check plan ssh-clean

up: infra ansible check            ## 전부 만들기

infra:                              ## VM + 인벤토리
	$(TF) init -input=false
	$(TF) apply -auto-approve

ansible:                            ## 설정만 다시 적용
	$(ANSIBLE) site.yml

plan:                               ## 바뀔 내용 미리 보기
	$(TF) plan
	$(ANSIBLE) site.yml --check --diff

check:                              ## LB로 10번 요청해서 분산 확인
	@LB=$$($(TF) output -json vms | jq -r '.lb1'); \
	for i in $$(seq 1 10); do curl -s http://$$LB/ | grep -o 'Hello from [a-z0-9]*'; done | sort | uniq -c

down: ssh-clean                     ## 전부 지우기
	$(TF) destroy -auto-approve

ssh-clean:                          ## 옛 호스트 키 지우기 (같은 IP로 새 VM이 생기면 경고 나는 것 방지)
	-@for ip in $$($(TF) output -json vms 2>/dev/null | jq -r '.[]'); do ssh-keygen -R $$ip >/dev/null 2>&1; done
```
- `terraform -chdir=terraform`: 폴더를 옮기지 않고 그 폴더에서 실행한 것처럼
- Makefile 안에서 쉘 변수 `$`는 `$$`로 쓴다
- `-auto-approve`: 확인 없이 진행. **자동화에서만** 쓴다. 손으로 할 때는 `make plan`으로 먼저 본다.

---

## Step 5. 한 방에 만들기 ⭐

```bash
time make up
```
✅ 예상 결과 (마지막 부분)
```
PLAY RECAP ***************************
lb1   : ok=... changed=... failed=0
web1  : ok=... changed=... failed=0
web2  : ok=... changed=... failed=0

      5 Hello from web1
      5 Hello from web2
```
> 💡 걸린 시간을 기록해 두자. 🅰 노트북은 보통 몇 분, 🅲 AWS는 조금 더 걸린다.

```bash
LB=$(terraform -chdir=terraform output -json vms | jq -r '.lb1')
curl -sI http://$LB/ | grep X-Upstream          # 어느 web 서버로 갔는지
for i in $(seq 1 6); do curl -s http://$LB/ | grep -o 'Hello from [a-z0-9]*'; done
```

🅲 AWS: web으로 직접 접속이 막혔는지도 확인
```bash
curl -m 3 http://<web1 공인 IP>/       # 타임아웃이어야 정상
```

### 멱등성 다시 확인
```bash
make up        # Terraform: No changes / Ansible: changed=0
```

---

## Step 6. 장애와 업데이트

### 6-1. web 하나가 죽었다
```bash
cd ansible
ansible web1 -b -m ansible.builtin.service -a "name=nginx state=stopped"
cd ..
make check
```
✅ 예상 결과: 전부 `Hello from web2` (LB가 실패한 서버를 건너뛴다: `max_fails`, `proxy_next_upstream`)
```bash
make ansible      # Ansible이 "nginx는 started여야 한다"를 다시 맞춘다
make check        # 다시 반반
```

### 6-2. 무중단 롤링 업데이트 (`serial`)
터미널 1: 요청을 계속 보낸다
```bash
LB=$(terraform -chdir=terraform output -json vms | jq -r '.lb1')
while true; do curl -s -o /dev/null -w "%{http_code} " http://$LB/; sleep 0.2; done
```

터미널 2: web play에 `serial: 1`을 넣고, nginx를 **재시작**하는 업데이트를 해본다.
📄 `ansible/site.yml`의 웹 서버 play
```yaml
- name: 웹 서버
  hosts: web
  become: true
  serial: 1                  # 한 번에 1대씩
  roles:
    - web
  post_tasks:
    - name: 업데이트 후 헬스체크 통과해야 다음 서버로
      ansible.builtin.uri:
        url: "http://localhost/health"
      register: h
      retries: 10
      delay: 2
      until: h.status == 200
```
```bash
cd ansible
ansible-playbook site.yml --limit web -e 'web_message="v2 released"' \
  -e web_color='#6b46c1'
cd ..
```
→ 터미널 1에서 `200`이 계속 나오는지, 웹 페이지가 한 대씩 v2로 바뀌는지 확인한다.
> 💡 `serial` 없이 실행하면 두 대가 동시에 바뀐다. 이 예제는 index.html만 바뀌어서 끊김이 거의 없지만, 서비스 재시작이 필요한 업데이트라면 `serial`이 없을 때 **모든 서버가 동시에 내려가는 순간**이 생긴다.
> 💡 실무에서는 업데이트 전 LB에서 해당 서버를 빼고(drain), 업데이트 후 다시 넣는 task를 `pre_tasks`/`post_tasks`에 `delegate_to: lb1`로 넣는다.

### 6-3. 서버를 가축처럼: web2 교체 ⭐
"web2가 이상하다 → 고치지 말고 새로 만든다"
```bash
terraform -chdir=terraform state list | grep web2
terraform -chdir=terraform apply -replace='module.vm["web2"].<VM 리소스>'
# 🅰 module.vm["web2"].libvirt_domain.this  (디스크까지 바꾸려면 libvirt_volume.root도)
# 🅱 module.vm["web2"].proxmox_virtual_environment_vm.this
# 🅲 module.vm["web2"].aws_instance.this
make ssh-clean
make ansible
make check
```
✅ 예상 결과: 새 web2가 설정되고, (🅰 🅲는 IP가 바뀌었다면) LB의 upstream도 새 IP로 다시 만들어진다.
→ **새 서버가 기존 서버와 똑같이 맞춰지는 것**, 이게 IaC + 구성 관리의 핵심이다.

---

## Step 7. 처음부터 다시 ⭐

```bash
make down
make up
```
✅ 예상 결과: 아무 손도 안 대고 Step 5와 같은 결과.
> ✍️ 실패했다면 어디서 실패했는지 기록해 두자. 대부분 "처음 한 번은 손으로 했던 것"이 코드에 빠져 있는 경우다. 그걸 찾아서 코드에 넣는 게 이 단계의 진짜 공부다.

---

## Step 8. 보너스

### 8-1. Dynamic Inventory
지금은 Terraform이 인벤토리 파일을 만든다. 대신 **Ansible이 직접 API를 조회**해서 서버 목록을 만들 수도 있다.

🅲 AWS: `amazon.aws.aws_ec2` 플러그인
```bash
ansible-galaxy collection install amazon.aws
pip install --user boto3 botocore         # 또는 pipx inject ansible boto3
```
Terraform 모듈의 `aws_instance` 태그에 `Role = <role>`을 추가하고 apply 한다.

📄 `ansible/inventory.aws_ec2.yml` (파일 이름이 `aws_ec2.yml`로 끝나야 인식된다)
```yaml
plugin: amazon.aws.aws_ec2
regions: [ap-northeast-2]
profile: tfa
filters:
  tag:Project: hello_tf_ansible
  instance-state-name: running
keyed_groups:
  - key: tags.Role
    prefix: ""
    separator: ""
hostnames:
  - tag:Name
compose:
  ansible_host: public_ip_address
  private_ip: private_ip_address
```
```bash
cd ansible
ansible-inventory -i inventory.aws_ec2.yml --graph
```

🅱 Proxmox: `community.proxmox.proxmox` 플러그인 (예전엔 `community.general`에 있었다)
- 컬렉션 설치 후 `ansible-doc -t inventory community.proxmox.proxmox`로 옵션 확인
- VM의 `tags`(`tfa`, 역할)로 그룹을 만들고, IP는 고정 IP 규칙이나 guest agent로 가져온다

🅰 노트북: 정적 파일이 가장 단순하다. (libvirt 인벤토리 플러그인도 있지만 SSH가 아니라 libvirt 연결 방식이라 이 실습과 맞지 않는다)

**정적 파일 vs Dynamic Inventory**
| | Terraform이 만든 파일 | Dynamic Inventory |
|---|---|---|
| 정확성 | Terraform이 아는 것만 | 실제 클라우드에 있는 것 전부 |
| 의존성 | Terraform state 필요 | API 인증 필요 |
| 적합한 곳 | 소규모, 한 팀이 관리 | 여러 팀/도구가 서버를 만드는 환경 |

### 8-2. Terraform에서 Ansible 호출하기
```hcl
resource "terraform_data" "ansible" {
  triggers_replace = [local_file.inventory.content]
  provisioner "local-exec" {
    working_dir = "${path.module}/../ansible"
    command     = "ansible-playbook site.yml"
  }
}
```
`terraform apply` 하나로 끝나서 편해 보이지만,
- Ansible이 실패하면 Terraform apply도 실패로 남고, 설정만 다시 돌리기가 애매하다
- 인벤토리가 안 바뀌면 Ansible이 다시 안 돈다 (드리프트 복구 불가)

→ 이 실습에서는 **Makefile로 단계를 나누는 쪽**을 추천한다. 직접 바꿔 보고 장단점을 비교해 본다.

---

## Step 9. 정리

```bash
make down
```
- 🅲 AWS: 루트 README의 태그 검색으로 남은 리소스 확인

---

## ✅ 정리하며 확인할 것
- [ ] Terraform과 Ansible의 책임 경계를 설명할 수 있다
- [ ] `make down && make up`으로 같은 결과가 나온다
- [ ] `groups`, `hostvars`로 다른 서버 정보를 설정에 넣을 수 있다
- [ ] 서버를 고치지 않고 교체하는 흐름(`-replace` → Ansible)을 해봤다

👉 다음: [07_k3s-cluster](../07_k3s-cluster/README.md)
