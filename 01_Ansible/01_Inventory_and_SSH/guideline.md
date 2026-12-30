# A01 · SSH로 제어할 호스트 등록하기

**목표** — 인벤토리의 별칭, 그룹, 실제 주소를 구분한다. Fedora는 제어 노드, Ubuntu VM은 관리 노드가 된다. VM에는 Python과 SSH가 필요하며 Ansible은 Fedora에서 실행한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다.

```bash
mkdir -p "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab" &&
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/01_Ansible/01_Inventory_and_SSH/lab"
```

## 작업 폴더

**A01부터 A06까지 이 `01_Inventory_and_SSH/lab/`을 공통 작업 폴더로 사용한다.** 이후 세션에는 가이드만 두고 인벤토리와 플레이북은 이곳에서 계속 고친다.

## 직접 등록하기

1. [T05](../../00_Terraform/05_Libvirt_VM/guideline.md)의 VM이 켜져 있는지 확인한다. 새 셸에서는 주소를 다시 입력한다.

   ```bash
   virsh -c qemu:///system domifaddr lab-web01 --source lease
   read -rp 'VM IPv4 > ' VM_IP
   ssh -i ~/.ssh/iac_lab "ubuntu@$VM_IP" 'id -un && hostname && python3 --version && sudo -n true'
   ```

2. 아래 형태로 `inventory.ini`를 작성한다. `VM_IPV4`를 실제 주소로 바꾼다. SSH 에이전트에 암호 문구가 있는 키를 등록하려면 `ssh-add ~/.ssh/iac_lab`을 사용한다.

   ```ini
   [web]
   web01 ansible_host=VM_IPV4 ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/iac_lab
   ```

2번 파일을 직접 입력하는 대신 아래 명령으로 작성해도 된다. 재생성 시에도 새 IP로 반복한다.

```bash
printf '[web]\nweb01 ansible_host=%s ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/iac_lab\n' "${VM_IP:?주소 확인}" > inventory.ini
cat inventory.ini
ssh-add -l
```

3. 대상 범위부터 확인한 뒤 모듈을 실행한다.

   ```bash
   ansible-inventory -i inventory.ini --graph
   ansible -i inventory.ini web --list-hosts
   ansible -i inventory.ini web -m ansible.builtin.ping
   ansible -i inventory.ini web01 -m ansible.builtin.setup -a 'filter=ansible_distribution*'
   ansible -i inventory.ini web -b -m ansible.builtin.command -a 'id -un'
   ```

`ping`은 SSH 접속과 원격 Python 모듈 실행을 검사한다. 마지막 명령의 `-b`는 권한 상승을 뜻한다. `command`는 단순 조회도 기본적으로 변경으로 보고할 수 있다.

## 별칭과 실제 호스트 비교

```bash
ansible-inventory -i inventory.ini --graph
ansible -i inventory.ini web01 -m ansible.builtin.command -a hostname
```

첫 명령에서 `web` 아래에 있는 `web01`은 Ansible이 대상을 선택할 때 쓰는 이름이다. 두 번째 명령의 출력인 `lab-web01`은 cloud-init이 게스트에 설정한 이름이다.

## 완료 기준과 문제 해결

- [ ] `web` 그룹에 `web01` 한 대만 있다. 결과에서 `pong`, Ubuntu, 권한 상승 후 `root`를 확인했다.
- [ ] 주소가 바뀌면 인벤토리에서 어떤 항목만 고치면 되는지 안다.
- `UNREACHABLE`이면 먼저 같은 키로 SSH가 되는지 확인한다. `Permission denied`는 계정과 키를, 시간 초과는 VM 상태와 DHCP 주소를 먼저 확인한다.
- 재생성한 VM의 호스트 키가 달라졌다면 이전 VM 삭제와 새 VM의 주소 및 신원을 확인한 뒤 해당 주소의 옛 항목만 `ssh-keygen -R "$VM_IP"`로 지우고 다시 접속한다. 호스트 키 검사는 유지한다.

[인벤토리 구성 문서](https://docs.ansible.com/projects/ansible/latest/inventory_guide/intro_inventory.html)에서 별칭과 그룹 변수를 찾아본다.

---

[← A00 · 로컬에서 시작](../00_Localhost/guideline.md) · [전체 로드맵](../../README.md) · [A02 · 플레이북과 권한 →](../02_Playbooks/guideline.md)
