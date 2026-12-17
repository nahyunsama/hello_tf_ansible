# 04_ansible-basics: Ansible 기초

03에서 Terraform이 VM 3대와 인벤토리 파일을 만들어줬다. 이제 그 VM **안쪽**을 Ansible로 설정한다.

> 🖥️ **환경 무관**: SSH만 되면 🅰 🅱 🅲 모두 똑같다. 인벤토리는 `../03_terraform-multi-vm/generated/hosts.ini`를 그대로 쓴다.

> YAML 파일을 **직접 타이핑**하고, 실행 결과의 색깔(초록 `ok`, 노랑 `changed`, 빨강 `failed`)을 매번 확인한다.
> Ansible 공부의 핵심은 **"두 번 실행해도 안전한가(멱등성)"**를 계속 의식하는 것이다.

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

---

## 0. 시작 전에

### YAML 작성 규칙
- 들여쓰기는 **스페이스 2칸**, 탭 금지 (hello_k8s와 같다)
- 목록은 `- `, 문자열에 `:`나 `{`가 들어가면 따옴표로 감싼다
- `{{ 변수 }}`로 시작하는 값은 **반드시 따옴표**: `path: "{{ home }}/x"`

### 모듈 이름은 FQCN으로
`apt` 대신 `ansible.builtin.apt`처럼 전체 이름(Fully Qualified Collection Name)을 쓴다. 같은 이름의 모듈이 다른 컬렉션에 있어도 헷갈리지 않고, ansible-lint도 이걸 권장한다.

### 현재 상태 확인
```bash
cat ../03_terraform-multi-vm/generated/hosts.ini
cd ~/program/hello_tf_ansible/04_ansible-basics
```

---

## Step 1. ansible.cfg

📄 `ansible.cfg`
```ini
[defaults]
inventory = ../03_terraform-multi-vm/generated/hosts.ini
interpreter_python = auto_silent
forks = 10
callback_result_format = yaml

[ssh_connection]
pipelining = True
```
- `inventory`: 매번 `-i`를 안 붙여도 된다
- `interpreter_python = auto_silent`: 서버의 Python을 자동으로 찾고, 그 경고를 숨긴다
- `callback_result_format = yaml`: 에러 메시지를 사람이 읽기 좋게
- `pipelining`: SSH 왕복 횟수를 줄여서 빨라진다

> ⚠️ Ansible은 **현재 폴더의 `ansible.cfg`**를 읽는다. 반드시 이 폴더에서 명령을 실행하자. 어떤 설정 파일을 읽었는지는 `ansible --version`의 `config file =` 줄에서 확인한다.

```bash
ansible --version | grep 'config file'
ansible-inventory --graph
ansible-inventory --host web1
```

---

## Step 2. ad-hoc 명령

playbook 없이 명령 한 줄로 모듈 하나를 실행하는 방식이다. 확인/조회용으로 자주 쓴다.

```bash
ansible all -m ansible.builtin.ping
```
✅ 예상 결과
```
lb1 | SUCCESS => {
    "changed": false,
    "ping": "pong"
}
...
```
> `ping`은 ICMP가 아니라 "SSH 접속 + Python 실행"이 되는지 확인하는 모듈이다.

```bash
ansible all -a "uptime"                         # -m 생략 시 command 모듈
ansible web -a "hostname -I"                    # web 그룹만
ansible 'web1,lb1' -a "df -h /"                 # 호스트 여러 개
ansible all -a "cloud-init status --wait"       # 첫 부팅 설정이 끝났는지 (apt 락 에러 예방)
```

### facts 보기
```bash
ansible web1 -m ansible.builtin.setup | less
ansible web1 -m ansible.builtin.setup -a "filter=ansible_distribution*"
ansible all -m ansible.builtin.setup -a "filter=ansible_default_ipv4"
```

---

## Step 3. 멱등성 체감하기 ⭐

### 3-1. 모듈로 설치
```bash
ansible all -b -m ansible.builtin.apt -a "name=htop state=present update_cache=true"
```
- `-b` (`--become`): sudo로 실행
- 결과: **노란색 `CHANGED`**

똑같이 한 번 더
```bash
ansible all -b -m ansible.builtin.apt -a "name=htop state=present update_cache=true"
```
✅ 예상 결과: 이번엔 `SUCCESS`, `"changed": false`(패키지 부분). 이미 원하는 상태라서 아무것도 안 했다.

> 💡 `update_cache=true`는 매번 캐시를 갱신하므로 `changed`가 될 수 있다. `cache_valid_time=3600`을 붙이면 1시간 안에는 다시 갱신하지 않는다.

### 3-2. shell로 설치
```bash
ansible all -b -m ansible.builtin.shell -a "apt-get install -y htop"
ansible all -b -m ansible.builtin.shell -a "apt-get install -y htop"
```
✅ 예상 결과: 두 번 다 `CHANGED`.
→ `shell`/`command`는 Ansible이 **결과를 판단할 수 없어서** 무조건 "바꿨다"고 보고한다. 그래서 모듈이 있으면 모듈을 쓰고, shell은 최후의 수단으로 쓴다. (어쩔 수 없이 쓸 때는 `creates`, `changed_when`으로 멱등하게 만든다 → 07단계)

### 3-3. 원상 복구
```bash
ansible all -b -m ansible.builtin.apt -a "name=htop state=absent"
```
> Ansible은 "설치해라"가 아니라 **"이 상태여야 한다(`present`/`absent`)"**로 말한다. Terraform과 같은 선언형 사고방식이다.

---

## Step 4. 첫 playbook

📄 `site.yml`
```yaml
- name: 모든 서버 기본 설정
  hosts: all
  become: true

  tasks:
    - name: 기본 패키지 설치
      ansible.builtin.apt:
        name:
          - htop
          - curl
          - vim
          - tree
        state: present
        update_cache: true
        cache_valid_time: 3600

    - name: 실습용 사용자 생성
      ansible.builtin.user:
        name: lab
        shell: /bin/bash
        groups: sudo
        append: true

    - name: 로그인 메시지(motd) 파일
      ansible.builtin.copy:
        dest: /etc/motd
        content: |
          =========================================
           이 서버는 Ansible이 관리합니다.
           손으로 고치면 다음 실행 때 덮어씌워져요.
          =========================================
        owner: root
        group: root
        mode: "0644"

    - name: 시간 동기화 서비스 실행 중 + 부팅 시 자동 시작
      ansible.builtin.service:
        name: systemd-timesyncd
        state: started
        enabled: true
```

### 실행 전에 미리 보기
```bash
ansible-playbook site.yml --syntax-check
ansible-playbook site.yml --check --diff
```
- `--check`: 실제로 바꾸지 않고 "바뀔 것"만 보여준다 (Terraform의 plan과 비슷)
- `--diff`: 파일 내용이 어떻게 바뀌는지 diff로

### 실행
```bash
ansible-playbook site.yml
```
✅ 예상 결과 (마지막 요약)
```
PLAY RECAP *********************************************************
lb1    : ok=5    changed=3    unreachable=0    failed=0    skipped=0 ...
web1   : ok=5    changed=3    ...
web2   : ok=5    changed=3    ...
```
한 번 더 실행하면 `changed=0`이어야 한다. **두 번째 실행에서 changed가 0인 playbook이 좋은 playbook이다.**

```bash
ansible-playbook site.yml
ssh -i ~/.ssh/tfa_lab ubuntu@<web1 IP>      # 로그인 메시지 확인
```

### 손으로 고치면?
```bash
ansible web1 -b -a "sh -c 'echo hacked >> /etc/motd'"
ansible-playbook site.yml --check --diff --limit web1
ansible-playbook site.yml --limit web1
```
→ diff에 `hacked` 줄이 사라지는 게 보이고, 실행하면 원래대로 돌아온다. Ansible식 **드리프트 복구**다.

### 자주 쓰는 옵션
```bash
ansible-playbook site.yml --limit web           # 그룹/호스트 제한
ansible-playbook site.yml --list-tasks          # 실행될 task 목록
ansible-playbook site.yml --start-at-task "로그인 메시지(motd) 파일"
ansible-playbook site.yml -v                    # -vv, -vvv 로 갈수록 자세히 (SSH 문제는 -vvvv)
```

---

## Step 5. 변수: group_vars, host_vars

인벤토리의 그룹/호스트 이름과 **같은 이름의 파일**을 만들면 자동으로 변수가 붙는다.

📄 `group_vars/all.yml`
```yaml
motd_title: "tfa lab server"
common_packages:
  - htop
  - curl
  - vim
  - tree
```

📄 `group_vars/web.yml`
```yaml
motd_title: "tfa WEB server"
```

📄 `host_vars/web1.yml`
```yaml
motd_title: "tfa WEB server #1 (canary)"
```

`site.yml`을 변수를 쓰도록 수정
```yaml
    - name: 기본 패키지 설치
      ansible.builtin.apt:
        name: "{{ common_packages }}"
        state: present
        update_cache: true
        cache_valid_time: 3600
    ...
    - name: 로그인 메시지(motd) 파일
      ansible.builtin.copy:
        dest: /etc/motd
        content: |
          ===== {{ motd_title }} =====
          host: {{ inventory_hostname }} / ip: {{ ansible_default_ipv4.address }}
        owner: root
        group: root
        mode: "0644"
```
```bash
ansible-inventory --host web1         # motd_title 값 확인
ansible-inventory --host web2
ansible-playbook site.yml --diff
ansible all -a "cat /etc/motd"
```
✅ 예상 결과: lb1은 `tfa lab server`, web2는 `tfa WEB server`, web1은 `... #1 (canary)`
→ **더 구체적인 쪽이 이긴다**: all < 그룹 < 호스트. (전체 우선순위는 05단계에서)

> 💡 `-e`(extra vars)는 무엇보다 강하다: `ansible-playbook site.yml -e motd_title=EMERGENCY --check --diff`

---

## Step 6. facts, register, when, loop

📄 `facts.yml`
```yaml
- name: facts와 조건문 연습
  hosts: all
  gather_facts: true

  tasks:
    - name: OS 정보 출력
      ansible.builtin.debug:
        msg: "{{ inventory_hostname }}: {{ ansible_facts['distribution'] }} {{ ansible_facts['distribution_version'] }}, {{ ansible_facts['memtotal_mb'] }}MB"

    - name: 디스크 사용량 확인
      ansible.builtin.command: df -h /
      register: df_result
      changed_when: false            # 조회만 하는 명령은 changed가 아니라고 알려준다

    - name: 결과 출력
      ansible.builtin.debug:
        var: df_result.stdout_lines

    - name: web 그룹일 때만 실행
      ansible.builtin.debug:
        msg: "나는 웹 서버다"
      when: "'web' in group_names"

    - name: 메모리가 1.5GB보다 작으면 경고
      ansible.builtin.debug:
        msg: "메모리가 작음 ({{ ansible_facts['memtotal_mb'] }}MB)"
      when: ansible_facts['memtotal_mb'] < 1536

    - name: 여러 디렉터리 만들기 (loop)
      become: true
      ansible.builtin.file:
        path: "/opt/lab/{{ item }}"
        state: directory
        mode: "0755"
      loop:
        - logs
        - data
        - tmp
```
```bash
ansible-playbook facts.yml
ansible-playbook facts.yml     # 두 번째: changed=0 인지
```
- `register`: task 결과를 변수에 저장
- `changed_when: false`: 조회용 명령이 `changed`로 찍히지 않게
- `when`: 조건이 거짓이면 `skipping`
- `group_names`, `inventory_hostname`: Ansible이 자동으로 만들어주는 **매직 변수**

---

## Step 7. 일부러 망가뜨리기 💥

### 7-1. 서버 하나가 죽었다
- 🅰 `virsh -c qemu:///system shutdown tfa-web2`
- 🅱 Proxmox UI에서 tfa-web2 Shutdown
- 🅲 `aws ec2 stop-instances --profile tfa --instance-ids <id>` (⚠️ 다시 켜면 **공인 IP가 바뀐다** → 03에서 `terraform apply`로 인벤토리 갱신)

```bash
ansible-playbook site.yml
```
✅ 예상 결과: web2만 `UNREACHABLE`, 나머지는 정상 진행. 한 서버가 죽어도 다른 서버 작업은 멈추지 않는다.
→ 다시 켜고 실행하면 web2도 맞춰진다.

### 7-2. 문법 오류
- [ ] `site.yml`에서 `ansible.builtin.apt:` 아래 들여쓰기를 한 칸 틀리게 → `--syntax-check`
- [ ] `{{ motd_title }}`를 따옴표 없이 값 맨 앞에 쓰기 → 에러 메시지 확인
- [ ] 없는 패키지 `name: htopp` → `failed`, 그 호스트는 **이후 task가 실행되지 않음**

### 7-3. become을 빼면
`site.yml`에서 `become: true`를 지우고 실행 → `Permission denied` 류의 에러. 어떤 task가 root 권한이 필요한지 생각해 본다.

---

## Step 8. 정리

VM은 05에서 계속 쓰므로 지우지 않는다. 만든 사용자/디렉터리만 치워도 되고, 그대로 둬도 된다.
```bash
ansible all -b -m ansible.builtin.user -a "name=lab state=absent remove=true"
ansible all -b -m ansible.builtin.file -a "path=/opt/lab state=absent"
```

---

## ✅ 정리하며 확인할 것
- [ ] ad-hoc과 playbook을 언제 쓰는지 구분할 수 있다
- [ ] `command`/`shell`보다 전용 모듈이 나은 이유(멱등성)를 설명할 수 있다
- [ ] `--check --diff`를 실행 전 습관으로 쓴다
- [ ] group_vars/host_vars의 우선순위를 안다

👉 다음: [05_ansible-roles](../05_ansible-roles/README.md)
