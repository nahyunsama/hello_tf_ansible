# 07_k3s-cluster: 종합 — k3s 클러스터를 코드로 만들기 ⭐

지금까지 배운 것을 전부 써서 **쿠버네티스 클러스터**를 코드로 찍어낸다. Terraform으로 VM 3대를 만들고, Ansible로 k3s를 설치해서 노드를 서로 연결한 뒤, 노트북의 `kubectl`로 접속한다. 마지막에는 [hello_k8s](../../hello_k8s/README.md)에서 minikube로 했던 실습을 이 클러스터 위에서 다시 돌린다.

> 🖥️ Terraform 부분은 06을 복사해서 VM 목록과 (🅲) 보안 그룹만 바꾸고, Ansible 부분은 새 role(`k3s_server`, `k3s_agent`)을 만든다.

> 06의 파이프라인 구조를 그대로 쓰고, 역할만 `lb/web` → `k3s_server/k3s_agent`로 바꾼다.
> 새로 배우는 핵심은 **"한 서버에서 만든 값(토큰)을 다른 서버에 넘기는 방법"**과 **"셸 스크립트 설치를 멱등하게 만드는 방법"**이다.

## 만들 구조
```
make up
 ├─ terraform apply ──▶ tfa-k3s1 (server)   tfa-k3s2 (agent)   tfa-k3s3 (agent)
 └─ ansible-playbook
      ├ 1) common               (all)
      ├ 2) k3s_server           k3s1: k3s 설치 → node-token 읽기(slurp)
      ├ 3) k3s_agent            k3s2, k3s3: K3S_URL=https://<k3s1>:6443 + 토큰으로 조인
      └ 4) kubeconfig 가져오기   k3s1:/etc/rancher/k3s/k3s.yaml → 노트북 ./kubeconfig (127.0.0.1 → server IP)

노트북: KUBECONFIG=./kubeconfig kubectl get nodes
NAME       STATUS   ROLES                  AGE
tfa-k3s1   Ready    control-plane,master   3m
tfa-k3s2   Ready    <none>                 2m
tfa-k3s3   Ready    <none>                 2m
```

| hello_k8s (minikube) | 07 (k3s) |
|---|---|
| `minikube start --nodes 3` 한 줄 | Terraform + Ansible로 직접 구성 |
| Docker 컨테이너가 노드 | 진짜 VM이 노드 |
| CNI: kindnet | CNI: flannel (k3s 기본) |
| StorageClass: `standard`, `csi-hostpath-sc` | StorageClass: `local-path` (k3s 기본) |
| Ingress: `minikube addons enable ingress` | Ingress: Traefik (k3s 기본 내장) |
| LoadBalancer: `minikube tunnel` | LoadBalancer: ServiceLB (k3s 기본 내장) |

🅲 AWS 보안 그룹
| 포트 | 출발지 | 용도 |
|---|---|---|
| 22/tcp | 내 IP | SSH (Ansible) |
| 6443/tcp | 내 IP | 노트북 `kubectl` → API 서버 |
| 30000-32767/tcp | 내 IP | NodePort 실습 (선택) |
| 전체 | 같은 보안 그룹(self) | 노드끼리 통신 (6443, kubelet 10250, flannel VXLAN 8472/udp ...) |

## 학습 키워드
여러 호스트 간 값 전달(`slurp` → `set_fact` → `hostvars`) · `get_url` · `environment` · `creates` vs 버전 비교로 멱등성 · `fetch` · `delegate_to: localhost` · `serial` 롤링 업그레이드 + drain · 노드 교체

## 체크리스트
- [ ] 06의 Terraform 복사, VM 목록을 `k3s1`(server), `k3s2`, `k3s3`(agent)로, 스펙 2CPU/2GB
- [ ] (🅲) k3s 보안 그룹: 6443 ← 내 IP, 노드끼리 self 전체 허용
- [ ] `k3s_server` role: 설치 스크립트 + 버전 고정 + `creates`로 멱등성
- [ ] node-token을 `slurp`로 읽어서 agent에 전달 (`hostvars`)
- [ ] `k3s_agent` role: server의 **사설 IP**로 조인
- [ ] kubeconfig를 `fetch`로 가져와서 server 주소 바꾸기
- [ ] 노트북에서 `kubectl get nodes -o wide` → 3 nodes Ready
- [ ] hello_k8s의 [00_podinfo/01-basic-deploy](../../hello_k8s/00_podinfo/01-basic-deploy/guideline.md) 배포, 파드가 노드 3대에 퍼지는지
- [ ] playbook 두 번째 실행에서 `changed=0`
- [ ] `k3s_version` 변수만 바꿔서 server → agent 순서로 한 대씩 업그레이드 (drain/uncordon)
- [ ] agent 하나를 `-replace`로 새로 만들어서 다시 조인 (중복 노드 이름 함정)
- [ ] `make down && make up`으로 클러스터 통째로 다시 만들기
- [ ] (보너스) 공식 [k3s-ansible](https://github.com/k3s-io/k3s-ansible)과 내 role 비교

## 최종 파일 구조
```
07_k3s-cluster/
├── README.md
├── Makefile
├── kubeconfig               ← make up 하면 생김 (gitignore!)
├── terraform/               ← 06에서 복사 후 수정
└── ansible/
    ├── ansible.cfg
    ├── site.yml             ← 설치
    ├── upgrade.yml          ← 롤링 업그레이드
    ├── group_vars/all.yml   ← k3s_version
    └── roles/
        ├── common/          ← 05에서 복사
        ├── k3s_server/
        └── k3s_agent/
```

## 필요한 것
- 06 실습 완료 (Makefile, 파이프라인 흐름)
- 노트북에 `kubectl` (hello_k8s에서 쓰던 것)
- 🅰 노트북 RAM 여유 6GB 이상 (VM 3대 × 2GB)
- 🅲 t3.small 3대 (t3.micro는 메모리 1GB라 k3s server가 버거움). **실습 끝나면 `make down`**

## 사용법
```bash
cd ~/program/hello_tf_ansible/07_k3s-cluster
make up
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes -o wide
make down
```

> ⚠️ `kubeconfig` 파일에는 **클러스터 관리자 인증서**가 들어 있다. 절대 커밋하지 않는다.

---

## 0. 시작 전에

### k3s 설치 원리
k3s는 공식 설치 스크립트(`https://get.k3s.io`)에 **환경 변수**를 넘겨서 설치한다.
```bash
# server
INSTALL_K3S_VERSION=<버전> INSTALL_K3S_EXEC="server ..." sh install.sh
#   → /var/lib/rancher/k3s/server/node-token 생성 (조인용 비밀 토큰)
#   → /etc/rancher/k3s/k3s.yaml 생성 (kubeconfig, 주소는 127.0.0.1)

# agent
INSTALL_K3S_VERSION=<버전> K3S_URL=https://<server IP>:6443 K3S_TOKEN=<토큰> sh install.sh
```
Ansible로 옮기면 어려운 점이 두 가지다.
1. **토큰**은 server를 설치해야 생기고, agent가 그 값을 알아야 한다 → `slurp` + `hostvars`
2. 설치 스크립트를 그냥 `command`로 돌리면 **매번 다시 설치**한다 → `creates` 또는 버전 비교

### 06 정리
```bash
cd ~/program/hello_tf_ansible/06_tf-ansible-pipeline && make down
cd ~/program/hello_tf_ansible/07_k3s-cluster
```

---

## Step 1. Terraform (06에서 복사)

```bash
mkdir -p terraform
cp -r ../06_tf-ansible-pipeline/terraform/{*.tf,inventory.tftpl,terraform.tfvars,modules} terraform/
rm -f terraform/backend.tf          # 🅲 원격 state를 쓴다면 key를 07용으로 바꿔서 다시 만든다
```

📄 `terraform/terraform.tfvars`의 `vms`
```hcl
# 🅰 노트북
vms = {
  k3s1 = { role = "k3s_server", cpu = 2, memory_mb = 2048 }
  k3s2 = { role = "k3s_agent",  cpu = 2, memory_mb = 2048 }
  k3s3 = { role = "k3s_agent",  cpu = 2, memory_mb = 2048 }
}

# 🅱 Proxmox: + vm_id, ip_cidr (받은 범위 안에서)
vms = {
  k3s1 = { role = "k3s_server", cpu = 2, memory_mb = 2048, vm_id = 9121, ip_cidr = "10.10.0.121/24" }
  k3s2 = { role = "k3s_agent",  cpu = 2, memory_mb = 2048, vm_id = 9122, ip_cidr = "10.10.0.122/24" }
  k3s3 = { role = "k3s_agent",  cpu = 2, memory_mb = 2048, vm_id = 9123, ip_cidr = "10.10.0.123/24" }
}

# 🅲 AWS
vms = {
  k3s1 = { role = "k3s_server", instance_type = "t3.small" }
  k3s2 = { role = "k3s_agent",  instance_type = "t3.small" }
  k3s3 = { role = "k3s_agent",  instance_type = "t3.small" }
}
```
> 💡 디스크는 10GB로도 실습은 되지만, 이미지를 많이 받으면 부족할 수 있다. 모듈의 디스크 크기를 20GB로 늘려도 좋다.

### 🅲 AWS: k3s 보안 그룹
📄 `terraform/shared.tf`에서 06의 `lb`, `web` 보안 그룹과 `role_security_groups`를 지우고 추가
```hcl
resource "aws_security_group" "k3s" {
  name   = "tfa-k3s"
  vpc_id = aws_vpc.lab.id

  ingress {
    description = "kubectl from my IP"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  ingress {
    description = "NodePort from my IP"
    from_port   = 30000
    to_port     = 32767
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  ingress {
    description = "node to node (all)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true          # 이 보안 그룹이 붙은 인스턴스끼리 전부 허용
  }
}
```
📄 `terraform/main.tf`의 모듈 호출
```hcl
  security_group_ids = [aws_security_group.ssh.id, aws_security_group.k3s.id]
```
> 💡 실무라면 `self` 전체 허용 대신 6443/tcp, 10250/tcp, 8472/udp(flannel VXLAN) 등 필요한 포트만 연다. k3s 문서의 "Inbound Rules for K3s Nodes" 표를 참고.

```bash
terraform -chdir=terraform init
terraform -chdir=terraform validate
```

---

## Step 2. Ansible 뼈대

```bash
mkdir -p ansible/roles ansible/group_vars
cp -r ../05_ansible-roles/roles/common ansible/roles/
cp ../06_tf-ansible-pipeline/ansible/ansible.cfg ansible/
grep inventory ansible/ansible.cfg        # ../terraform/generated/hosts.ini 인지 확인
```
> vault는 이번에 쓰지 않는다. `ansible.cfg`에 `vault_password_file` 줄이 있으면 지운다.

📄 `ansible/group_vars/all.yml`
```yaml
k3s_version: "v1.32.3+k3s1"       # https://github.com/k3s-io/k3s/releases 에서 확인 후 고정
k3s_server_host: "{{ groups['k3s_server'][0] }}"
k3s_server_url: "https://{{ hostvars[k3s_server_host]['private_ip'] }}:6443"
```
> 💡 업그레이드 실습(Step 9)을 위해 **최신보다 한 단계 낮은 마이너 버전**으로 시작하자. 예: 최신이 1.33.x면 1.32.x로 시작.
> 💡 `private_ip`: 노드끼리는 사설 IP로 통신한다. 🅲 AWS에서 공인 IP로 조인하면 보안 그룹 `self` 규칙에 걸리지 않아서 실패한다.

---

## Step 3. k3s_server role

```bash
cd ansible
ansible-galaxy role init roles/k3s_server
```

📄 `roles/k3s_server/tasks/main.yml`
```yaml
- name: 설치 스크립트 내려받기
  ansible.builtin.get_url:
    url: https://get.k3s.io
    dest: /usr/local/bin/k3s-install.sh
    mode: "0755"

- name: k3s server 설치
  ansible.builtin.command: /usr/local/bin/k3s-install.sh
  environment:
    INSTALL_K3S_VERSION: "{{ k3s_version }}"
    INSTALL_K3S_EXEC: >-
      server
      --node-ip {{ private_ip }}
      --tls-san {{ ansible_host }}
      --write-kubeconfig-mode 0600
  args:
    creates: /usr/local/bin/k3s      # 이 파일이 있으면 실행 안 함 → 멱등성

- name: node-token 생성될 때까지 대기
  ansible.builtin.wait_for:
    path: /var/lib/rancher/k3s/server/node-token
    timeout: 120

- name: node-token 읽기
  ansible.builtin.slurp:
    src: /var/lib/rancher/k3s/server/node-token
  register: k3s_token_raw
  no_log: true

- name: 토큰을 변수로 저장 (agent가 hostvars로 읽어감)
  ansible.builtin.set_fact:
    k3s_token: "{{ k3s_token_raw.content | b64decode | trim }}"
  no_log: true

- name: API 서버 응답 대기
  ansible.builtin.command: k3s kubectl get --raw=/readyz
  register: readyz
  retries: 20
  delay: 3
  until: readyz.rc == 0
  changed_when: false
```
- `--tls-san {{ ansible_host }}`: API 서버 인증서에 **노트북이 접속할 주소**를 넣는다. 빠지면 `kubectl`이 `x509: certificate is valid for ..., not <IP>` 에러를 낸다. (🅲는 공인 IP)
- `creates`: 가장 단순한 멱등성 장치. 단점은 **버전이 바뀌어도 다시 실행하지 않는다**는 것 → Step 9에서 개선
- `slurp`: 원격 파일을 base64로 읽어온다 (`fetch`는 파일로 저장, `slurp`는 변수로)
- `set_fact`로 만든 변수는 **그 호스트의 hostvars**에 붙는다 → 다른 호스트가 `hostvars['k3s1']['k3s_token']`으로 읽을 수 있다

---

## Step 4. k3s_agent role

```bash
ansible-galaxy role init roles/k3s_agent
```

📄 `roles/k3s_agent/tasks/main.yml`
```yaml
- name: 설치 스크립트 내려받기
  ansible.builtin.get_url:
    url: https://get.k3s.io
    dest: /usr/local/bin/k3s-install.sh
    mode: "0755"

- name: k3s agent 설치 (server에 조인)
  ansible.builtin.command: /usr/local/bin/k3s-install.sh
  environment:
    INSTALL_K3S_VERSION: "{{ k3s_version }}"
    K3S_URL: "{{ k3s_server_url }}"
    K3S_TOKEN: "{{ hostvars[k3s_server_host]['k3s_token'] }}"
    INSTALL_K3S_EXEC: "agent --node-ip {{ private_ip }}"
  args:
    creates: /usr/local/bin/k3s
  no_log: true          # 토큰이 출력되지 않게

- name: k3s-agent 서비스 실행 중
  ansible.builtin.service:
    name: k3s-agent
    state: started
    enabled: true
```
> ⚠️ `hostvars[k3s_server_host]['k3s_token']`은 **같은 `ansible-playbook` 실행 안에서** server play가 먼저 돌아야 존재한다. `--limit k3s2`로 agent만 실행하면 토큰이 없어서 실패한다 (Step 8에서 직접 겪어본다).

---

## Step 5. site.yml

📄 `ansible/site.yml`
```yaml
- name: VM 준비 대기
  hosts: all
  gather_facts: false
  tasks:
    - name: SSH 접속 대기
      ansible.builtin.wait_for_connection:
        timeout: 300
    - name: cloud-init 완료 대기
      ansible.builtin.command: cloud-init status --wait
      changed_when: false

- name: 공통 설정
  hosts: all
  become: true
  roles:
    - common

- name: k3s server
  hosts: k3s_server
  become: true
  roles:
    - k3s_server

- name: k3s agent
  hosts: k3s_agent
  become: true
  roles:
    - k3s_agent

- name: kubeconfig 가져오기
  hosts: k3s_server
  become: true
  tasks:
    - name: 노트북으로 복사
      ansible.builtin.fetch:
        src: /etc/rancher/k3s/k3s.yaml
        dest: "{{ playbook_dir }}/../kubeconfig"
        flat: true

    - name: 서버 주소를 127.0.0.1 → 접속 가능한 IP로
      ansible.builtin.replace:
        path: "{{ playbook_dir }}/../kubeconfig"
        regexp: "https://127\\.0\\.0\\.1:6443"
        replace: "https://{{ ansible_host }}:6443"
      delegate_to: localhost
      become: false

    - name: kubeconfig 권한
      ansible.builtin.file:
        path: "{{ playbook_dir }}/../kubeconfig"
        mode: "0600"
      delegate_to: localhost
      become: false
```

---

## Step 6. Makefile

06의 `Makefile`을 복사하고 `check` 타깃만 바꾼다.
```bash
cd ..
cp ../06_tf-ansible-pipeline/Makefile .
```
📄 `Makefile`의 `check` 부분 (⚠️ 탭 들여쓰기)
```makefile
check:                              ## 노드 상태 확인
	KUBECONFIG=$(CURDIR)/kubeconfig kubectl get nodes -o wide
```
📄 `down` 타깃 끝에 kubeconfig 삭제 추가
```makefile
down: ssh-clean
	$(TF) destroy -auto-approve
	rm -f kubeconfig
```

---

## Step 7. 클러스터 만들기 ⭐

```bash
time make up
```
✅ 예상 결과
```
NAME       STATUS   ROLES                  AGE   VERSION        INTERNAL-IP ...
tfa-k3s1   Ready    control-plane,master   2m    v1.32.3+k3s1   ...
tfa-k3s2   Ready    <none>                 1m    v1.32.3+k3s1   ...
tfa-k3s3   Ready    <none>                 1m    v1.32.3+k3s1   ...
```
> 🅲 AWS는 노드 이름이 `ip-10-20-1-xx`처럼 나온다 (AWS 기본 호스트 이름).

```bash
export KUBECONFIG=$PWD/kubeconfig
kubectl get pods -A
kubectl get sc                    # local-path (default)
```

### 멱등성
```bash
make ansible        # changed=0 이어야 한다
```

### hello_k8s 실습 올리기
```bash
kubectl apply -f ~/program/hello_k8s/00_podinfo/namespace.yaml
kubectl apply -f ~/program/hello_k8s/00_podinfo/01-basic-deploy/
kubectl get pods -n lab -o wide          # 파드가 여러 노드에 퍼졌는지
kubectl port-forward -n lab svc/podinfo 9898:80    # 브라우저 http://localhost:9898
```
> 💡 hello_k8s의 다른 실습도 대부분 그대로 된다. 다른 점은 위 "만들 구조"의 비교 표 참고 (StorageClass 이름, Ingress 컨트롤러가 Traefik 등). 06-scheduling의 drain 실습을 **진짜 VM**으로 해보는 것도 추천.

---

## Step 8. 일부러 망가뜨리기 💥

### 8-1. agent만 따로 실행
```bash
cd ansible
ansible-playbook site.yml --limit k3s_agent
cd ..
```
✅ 예상 결과: 이미 설치돼 있는데도 `k3s agent 설치` task에서 **`k3s_token` is undefined** 에러.
→ `--limit` 때문에 server play가 안 돌아서 토큰 변수가 없다. 그런데 왜 `creates`가 막아주지 못했을까? `creates`는 **모듈 안에서** 검사되고, Ansible은 모듈을 실행하기 전에 `environment`의 변수부터 채우기 때문이다. (Step 9에서 `when`으로 바꾸면 task 자체가 건너뛰어져서 이 문제가 사라진다)

해결: server도 같이 포함한다. server는 이미 설치돼 있어서 토큰만 다시 읽는다.
```bash
cd ansible
ansible-playbook site.yml --limit 'k3s_agent,k3s_server'
cd ..
```

### 8-2. agent 교체: 중복 노드 이름 함정 ⭐
```bash
terraform -chdir=terraform apply -replace='module.vm["k3s3"].<VM 리소스>'
make ssh-clean
cd ansible && ansible-playbook site.yml --limit 'k3s3,k3s_server'; cd ..     # 8-1에서 배운 대로 server 포함
kubectl get nodes
```
✅ 예상 결과 (🅰 🅱처럼 **호스트 이름이 같은** 경우): 새 k3s3가 조인에 실패하거나 NotReady. agent 로그를 보면
```bash
ssh -i ~/.ssh/tfa_lab ubuntu@<k3s3 IP> sudo journalctl -u k3s-agent -n 30
# ... Node password rejected, duplicate hostname ...
```
→ k3s는 노드 이름별로 비밀번호를 기억한다. **같은 이름의 새 머신**은 다른 머신으로 보고 거부한다.
```bash
kubectl delete node tfa-k3s3            # 옛 노드 등록 삭제 (비밀번호 기록도 같이 지워진다)
ssh -i ~/.ssh/tfa_lab ubuntu@<k3s3 IP> sudo systemctl restart k3s-agent
kubectl get nodes
```
🅲 AWS는 호스트 이름이 IP 기반이라 이름이 바뀐다 → 새 노드는 바로 붙고, **옛 노드가 NotReady로 남는다** → `kubectl delete node <옛 이름>`

> 💡 노드 교체 = (1) `kubectl drain` → (2) `kubectl delete node` → (3) VM 교체 → (4) 조인. 이 순서를 playbook으로 만드는 것이 다음 숙제다.

---

## Step 9. 롤링 업그레이드 ⭐

### 9-1. 버전 비교로 멱등성 개선
`creates`는 "설치됐냐"만 본다. "**원하는 버전**이 설치됐냐"를 보게 바꾼다.

📄 `roles/k3s_server/tasks/main.yml`과 `roles/k3s_agent/tasks/main.yml`의 설치 task 앞에 추가
```yaml
- name: 설치된 k3s 버전 확인
  ansible.builtin.command: k3s --version
  register: k3s_installed
  changed_when: false
  failed_when: false              # 설치 안 돼 있으면 rc != 0, 그래도 실패 아님

- name: 설치/업그레이드가 필요한지 판단
  ansible.builtin.set_fact:
    k3s_needs_install: "{{ k3s_installed.rc != 0 or k3s_version not in k3s_installed.stdout }}"
```
설치 task에서 `args: creates: ...`를 지우고
```yaml
  when: k3s_needs_install | bool
```
```bash
make ansible        # 같은 버전이면 여전히 changed=0
```

### 9-2. upgrade.yml
📄 `ansible/upgrade.yml`
```yaml
- name: server 업그레이드
  hosts: k3s_server
  become: true
  roles:
    - k3s_server

- name: agent 한 대씩 업그레이드
  hosts: k3s_agent
  become: true
  serial: 1
  pre_tasks:
    - name: 파드 비우기 (drain)
      ansible.builtin.command: >-
        k3s kubectl drain {{ ansible_hostname }}
        --ignore-daemonsets --delete-emptydir-data --timeout=120s
      delegate_to: "{{ k3s_server_host }}"
      changed_when: true
  roles:
    - k3s_agent
  post_tasks:
    - name: 노드 Ready 대기
      ansible.builtin.command: >-
        k3s kubectl wait --for=condition=Ready node/{{ ansible_hostname }} --timeout=120s
      delegate_to: "{{ k3s_server_host }}"
      changed_when: false

    - name: 다시 스케줄 가능하게 (uncordon)
      ansible.builtin.command: k3s kubectl uncordon {{ ansible_hostname }}
      delegate_to: "{{ k3s_server_host }}"
      changed_when: true
```
- `delegate_to: k3s1`: drain/uncordon은 **server에서** 실행해야 한다 (kubectl이 있는 곳)
- `{{ ansible_hostname }}`: 실제 호스트 이름(fact) = k8s 노드 이름. (🅲에서는 `ip-10-20-1-xx`라서 인벤토리 이름 `k3s2`를 쓰면 안 된다)
- `serial: 1`: 한 대씩. 한 대가 실패하면 거기서 멈춘다

### 9-3. 업그레이드 실행
📄 `group_vars/all.yml`에서 `k3s_version`을 다음 마이너 버전으로 (예: `v1.33.x+k3s1`, releases 페이지에서 확인)

터미널 1
```bash
kubectl get nodes -w
```
터미널 2
```bash
cd ansible
ansible-playbook upgrade.yml --check     # 무엇이 바뀔지 (command는 check 모드에서 건너뜀)
ansible-playbook upgrade.yml
```
✅ 예상 결과: 터미널 1에서 k3s1 버전이 먼저 바뀌고, k3s2 → `SchedulingDisabled` → 새 버전 Ready → k3s3 순서로 진행된다.
> ⚠️ k8s는 **마이너 버전을 하나씩만** 올리는 것이 원칙이다 (1.32 → 1.33 OK, 1.32 → 1.34 ✗).

---

## Step 10. 처음부터 다시 ⭐

```bash
make down
make up
kubectl get nodes
```
→ 클러스터가 통째로 다시 생긴다. hello_k8s 실습을 하다 클러스터를 망가뜨려도 **몇 분이면 새것**이 된다.

---

## Step 11. 보너스

- [ ] 공식 [k3s-ansible](https://github.com/k3s-io/k3s-ansible) 저장소를 받아서 내 인벤토리로 설치해 보고, 내 role과 무엇이 다른지 비교 (토큰 처리, 업그레이드, HA)
- [ ] server를 3대로 늘려서 HA(embedded etcd) 구성: 첫 server는 `--cluster-init`, 나머지는 `--server https://<첫 server>:6443`
- [ ] 06의 nginx LB 앞단 구성을 k3s 안의 Ingress(Traefik)로 옮기기
- [ ] Terraform으로 VM을 만들고 Ansible로 Argo CD까지 설치해서, hello_k8s `04_gitops`를 이 클러스터에서 진행

---

## Step 12. 정리

```bash
make down
```
- 🅰 `virsh -c qemu:///system list --all | grep tfa-`
- 🅱 Proxmox Pool `tfa-lab`
- 🅲 루트 README의 태그 검색 + (03에서 만들었다면) state 버킷

---

## ✅ 정리하며 확인할 것
- [ ] 한 호스트에서 만든 값을 다른 호스트에 넘기는 방법(`slurp` → `set_fact` → `hostvars`)을 설명할 수 있다
- [ ] `creates`와 버전 비교 방식의 멱등성 차이를 안다
- [ ] drain → 업그레이드 → uncordon을 `serial`로 자동화할 수 있다
- [ ] 노드를 교체할 때 중복 이름 문제를 피하는 순서를 안다
- [ ] `make down && make up`으로 클러스터를 다시 만들 수 있다

🎉 끝! 루트 [README](../README.md)의 진행 현황을 ✅로 바꾸자.
