# M03 · Nginx 로드밸런싱

**목표** — 노트북에서는 한 주소로 요청을 보내고, 응답에는 `web01`과 `web02`가 모두 나타나게 한다. 작업 위치는 [M00](../00_Terraform/guideline.md)의 `02_MultiVM/lab/`이다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다. 파일명 아래의 코드 전문을 편집기에 붙여 넣고 저장한다. Bash 블록은 터미널에서 실행한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/02_MultiVM/00_Terraform/lab"
```

## 1. 프록시를 어디서 실행할지 정하기

**두 대로 진행**하면 M01에서 지정한 대로 web01이 80번에서 정적 페이지를, 8080번에서 프록시를 제공한다. 추가 자원 없이 2단계로 간다.

**세 대로 진행**하려면 `free -h`, `vmstat 1 5`, `df -h /var/lib/libvirt/images`를 확인한다. 가용 메모리가 빠듯하거나 계속 스왑이 발생하면 두 대를 유지한다. 여유가 있으면 프록시를 처음 배포하기 전에 `local.nodes`에 lb01을 추가한다. 세 대 구성의 파일 전문은 다음과 같다.

`locals.tf`

```hcl
locals {
  nodes = {
    web01 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    web02 = { role = "web", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
    lb01 = { role = "loadbalancer", vcpu = 1, memory_mib = 1024, disk_gib = 10 }
  }
}
```

`terraform plan`에서 기존 웹 VM을 유지하고 lb01 전용 자원과 인벤토리만 바뀌는지 확인한 뒤 적용한다. [M01](../01_Inventory/guideline.md)의 SSH 및 cloud-init 확인을 새 VM에 반복한다. 이미 web01에 프록시를 배포했다면 그룹에서 빠져도 예전 설정이 남는다. 이 경우 구성을 바꾸기 전에 기존 프록시 설정 파일만 제거하고 Nginx 문법 검사와 reload를 마친다.

세 대를 선택하고 위 내용을 locals.tf에 저장한 경우에만 실행한다.

```bash
terraform fmt
terraform validate
terraform plan
terraform apply
terraform output ips
virsh -c qemu:///system domifaddr mv-lb01 --source lease
read -rp 'lb01 IPv4 > ' LB
ssh -i ~/.ssh/iac_lab "ubuntu@$LB" 'cloud-init status --wait && hostname && sudo -n true'
```

두 구성 모두 그룹을 확인한다.

```bash
ansible-inventory --graph
ansible web --list-hosts
ansible loadbalancer --list-hosts
ansible all -m ansible.builtin.ping
```

`web`은 항상 두 대이고 `loadbalancer`는 web01 또는 lb01 한 대다. lb01은 웹 서버 그룹에 포함하지 않는다.

## 2. 프록시 역할 만들기

`site.yml`의 웹 배포 다음에 `hosts: loadbalancer`, `become: true`인 두 번째 play를 추가한다. 역할 이름은 `loadbalancer`로 한다.

| 파일 | 구현할 내용 |
| --- | --- |
| `roles/loadbalancer/tasks/main.yml` | Nginx 설치와 시작, 프록시 템플릿 배포, 설정 변경 시 핸들러 호출 |
| `roles/loadbalancer/templates/proxy.conf.j2` | 웹 그룹의 실제 주소로 upstream 목록을 생성하고 8080번에서 수신 |
| `roles/loadbalancer/handlers/main.yml` | `nginx -t` 성공 후 reload. [A03](../../01_Ansible/03_Templates_and_Handlers/guideline.md)처럼 검사와 reload 순서를 유지한다. |

템플릿 경로는 `/etc/nginx/conf.d/mv-proxy.conf`로 정한다. 아래 템플릿 전문에 upstream과 server 블록이 모두 들어 있다.

- `server` 블록에 `listen 8080;`을 선언하고 `location /` 안에서 `proxy_pass http://mv_web;`을 사용한다. 백엔드 포트는 80이다. 프록시 자신에게 요청이 되돌아가지 않는지 확인한다.
- 장애 실험을 위해 `proxy_connect_timeout 2s;`, `proxy_next_upstream error timeout;`, `proxy_next_upstream_tries 2;`를 설정한다. 이 실습은 GET 요청만 사용한다.
- 기존 웹 역할의 80번 사이트와 설정 파일은 유지한다. `web` 그룹에만 정의된 값을 프록시 역할이 직접 참조하지 않게 한다.
- [Nginx upstream 설정](https://nginx.org/en/docs/http/ngx_http_upstream_module.html)과 [요청 재시도 조건](https://nginx.org/en/docs/http/ngx_http_proxy_module.html#proxy_next_upstream)에서 실패 횟수와 대기 시간의 의미를 확인한다.

기존 site.yml에는 web play 하나만 있어야 한다. 아래 전체 예제에는 두 play가 모두 포함된다.

```bash
mkdir -p roles/loadbalancer/{templates,tasks,handlers}
grep -n 'hosts:' site.yml
```

### 프록시 역할 예제

앞에서 작성한 upstream 블록 바로 아래에 다음 내용을 붙인다.

`roles/loadbalancer/templates/proxy.conf.j2`

```jinja2
server {
    listen 8080;
    location / {
        proxy_pass http://mv_web;
        proxy_connect_timeout 2s;
        proxy_next_upstream error timeout;
        proxy_next_upstream_tries 2;
    }
}
```

`roles/loadbalancer/tasks/main.yml`

```yaml
- name: Nginx 설치
  ansible.builtin.apt:
    name: nginx
    state: present
    update_cache: true
    cache_valid_time: 3600
- name: 부팅 시 자동 시작 및 실행 유지
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
- name: 프록시 설정 배포
  ansible.builtin.template:
    src: proxy.conf.j2
    dest: /etc/nginx/conf.d/mv-proxy.conf
    mode: "0644"
  notify: [Validate proxy, Reload proxy]
```

`roles/loadbalancer/handlers/main.yml`

```yaml
- name: Validate proxy
  ansible.builtin.command: /usr/sbin/nginx -t
  changed_when: false
  when: not ansible_check_mode
- name: Reload proxy
  ansible.builtin.service:
    name: nginx
    state: reloaded
  when: not ansible_check_mode
```

웹과 프록시를 순서대로 배포하는 파일 전문이다. 기존 내용을 아래 코드로 교체한다.

`site.yml`

```yaml
- name: 웹 서버 구성
  hosts: web
  become: true
  roles: [web]
  post_tasks:
    - name: 실제 배포 결과 확인
      when: not ansible_check_mode
      block:
        - name: 게스트의 HTTP 응답 읽기
          ansible.builtin.uri:
            url: http://127.0.0.1/
            status_code: 200
            return_content: true
          register: page
        - name: 본문 비교
          ansible.builtin.assert:
            that: page.content | trim == (inventory_hostname ~ ' ' ~ web_message)

- name: 프록시 구성
  hosts: loadbalancer
  become: true
  roles: [loadbalancer]
```

## 3. 한 주소에서 응답 모으기

```bash
ansible-playbook site.yml --syntax-check
ansible-playbook site.yml
ansible loadbalancer -b -m ansible.builtin.command -a '/usr/sbin/nginx -t'
terraform output ips
read -rp '프록시 역할을 맡은 VM의 IPv4 > ' LB
```

Fedora의 Bash에 아래 함수를 정의한다. 이후 실습에서 셸을 다시 열면 `LB`와 함수를 다시 설정한다. 요청에 실패해도 횟수에 포함한다.

```bash
sample_multivm_responses() {
  for attempt in {1..20}; do
    if body=$(curl -fsS --max-time 4 "http://${LB:?LB 변수를 설정한다}:8080/"); then
      printf '%s\n' "$body"
    else
      printf '%s\n' 'REQUEST_FAILED'
    fi
  done
}
sample_multivm_responses | sort | uniq -c
```

## 완료 기준

- [ ] `web01 v1`과 `web02 v1`이 모두 나오고 실패는 없다. 요청이 정확히 번갈아 나오는지는 채점하지 않는다.
- [ ] 두 주소에 직접 접근할 때와 8080번 프록시로 접근할 때의 차이를 설명할 수 있다.
- [ ] 두 번째 `ansible-playbook site.yml`에서 모든 대상이 `changed=0`이다. 502가 발생하면 프록시에서 각 웹 서버의 80번 응답과 생성된 upstream 주소를 확인한다.

---

[← M02 · 웹 서버 동시 구성](../02_Web_Cluster/guideline.md) · [전체 로드맵](../../README.md) · [M04 · 순차 배포 →](../04_Rolling_Update/guideline.md)
