# M05 · 장애 복구와 재구축

**목표** — 서비스 중지, VM 교체, 전체 삭제를 구분한다. 세 단계마다 요청 결과와 Terraform 변경 범위를 비교한다. [M00](../00_Terraform/guideline.md)의 `02_MultiVM/lab/`에서 진행한다. 교체할 VM에 보관해야 할 데이터가 있으면 먼저 호스트에 옮긴다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다.

```bash
cd "${ROOT:?저장소 루트에서 export ROOT=$PWD 실행}/02_MultiVM/00_Terraform/lab"
```

## 1. 웹 서버 한 대만 멈추기

[M03](../03_Load_Balancing/guideline.md)의 `LB`와 `sample_multivm_responses`를 준비한다. `ansible web02 --list-hosts`로 실습 대상 한 대를 확인한다. **두 대 구성에서는 web01이 프록시도 맡으므로 web02에서만 장애를 만든다.**

```bash
sample_multivm_responses | sort | uniq -c
ansible web02 -b -m ansible.builtin.service -a 'name=nginx state=stopped'
sample_multivm_responses | sort | uniq -c
terraform plan
```

기준선에는 v2 두 종류가 보인다. 중지 후에는 web01 응답이 남는지, 실패하거나 지연된 요청이 있는지 기록한다. Nginx는 실제 요청을 보내다가 실패한 서버를 잠시 제외한다. Terraform이 추적하는 VM 자체는 그대로다.

```bash
ansible-playbook site.yml --limit web02
sleep 6
sample_multivm_responses | sort | uniq -c
```

프록시의 `fail_timeout=5s`가 지난 뒤 다시 요청해 양쪽 응답을 확인한다. 플레이북이 실패하면 원인을 확인하고 필요시 `ansible web02 -b -m ansible.builtin.service -a 'name=nginx state=started'`로 먼저 서비스를 복구한다.

## 2. web02를 새 디스크로 교체하기

### 교체 결과 자동 확인

2단계에서 web02를 제거하기 전에 같은 Bash 세션에 두 UUID를 저장한다.

```bash
before1=$(virsh -c qemu:///system domuuid mv-web01)
before2=$(virsh -c qemu:///system domuuid mv-web02)
```

1. `virsh -c qemu:///system domuuid mv-web01`과 `virsh -c qemu:///system domuuid mv-web02`로 UUID를 기록한다.
2. M00처럼 `local.nodes`에서 `web02`만 뺀다. `terraform plan`에서 해당 키의 네 리소스와 생성 인벤토리만 영향을 받는지 확인한다. 공유 원본, web01, 전용 lb01이 삭제 대상이면 중단한다.
3. 검토 후 `terraform apply`를 실행한다. `ansible-playbook site.yml --limit loadbalancer`로 프록시의 upstream도 갱신한다. 이제 web01만 응답해야 한다.
4. 원래 키를 복원하고 다시 계획·적용한다. [M01](../01_Inventory/guideline.md)처럼 새 주소, VM 신원, SSH 호스트 키와 cloud-init 완료를 확인한다. 이전 IP가 재사용됐다면 [A01](../../01_Ansible/01_Inventory_and_SSH/guideline.md)의 호스트 키 갱신 절차를 따른다.
5. `ansible-playbook site.yml`을 실행한다. 웹 서버 배포 후 프록시 설정이 갱신된다. web01의 UUID는 유지되고 web02의 UUID는 바뀌었는지, 두 서버가 다시 v2를 제공하는지 확인한다.

2~4번 실행 예시다. 각 계획에서 삭제 범위를 확인한다.

편집기에서 web02 행만 주석 처리한다. 선택한 lb01 설정은 유지한다.

```bash
terraform plan
terraform apply
ansible-playbook site.yml --limit loadbalancer
sample_multivm_responses | sort | uniq -c
```

편집기에서 web02 행만 복원한다. 선택한 lb01 설정은 유지한다.

```bash
terraform fmt
terraform plan
terraform apply
terraform output ips
virsh -c qemu:///system domifaddr mv-web02 --source lease
```

M01의 새 VM 접속 확인 후 실행한다.

```bash
ansible all -m ansible.builtin.ping
ansible-playbook site.yml
sample_multivm_responses | sort | uniq -c
```

복원과 재배포가 끝난 뒤 실행한다. web01의 UUID는 같고 web02의 UUID만 달라야 한다.

```bash
(
  set -e
  after1=$(virsh -c qemu:///system domuuid mv-web01)
  after2=$(virsh -c qemu:///system domuuid mv-web02)
  test "${before1:?기존 UUID 필요}" = "$after1"
  test "${before2:?기존 UUID 필요}" != "$after2"
  echo 'web01 유지 및 web02 교체 확인'
)
```

## 3. 전체 환경 재현

먼저 아래 정리 절차로 실습 자원을 지운다. 작성한 코드는 보존한다. 이어 같은 폴더에서 아래 명령을 **한 단계씩** 실행한다.

```bash
terraform plan
terraform apply
terraform output ips
ansible-inventory --graph
```

새 VM마다 M01의 SSH 신원 확인과 cloud-init 완료 검사를 반복한다. 프록시 IP가 바뀌면 `LB`도 다시 설정한다.

```bash
ansible all -m ansible.builtin.ping
ansible-playbook site.yml
sample_multivm_responses | sort | uniq -c
terraform plan
ansible-playbook site.yml
```

- [ ] 주소를 인벤토리에 손으로 입력하지 않고 두 웹 서버의 v2 응답을 확인했다.
- [ ] 마지막 계획의 인프라 변경이 없고 두 번째 플레이북에서 모든 서버가 `changed=0`이다.
- [ ] 아래 정리 절차로 재생성한 자원도 제거했다.

## 하루만 쉬었다가 재개할 때

`virsh -c qemu:///system list --all`로 이름을 확인한다. 개별 VM에 `virsh -c qemu:///system shutdown mv-web02`처럼 정상 종료를 요청한다. 전용 프록시가 있으면 먼저 종료하고 이어 웹 서버를 종료한다. 목록에서 종료 상태를 확인한다. 디스크와 인벤토리, state는 남는다.

다음 날에는 각 VM에 `virsh -c qemu:///system start mv-web01`처럼 시작 명령을 내린다. 웹 서버부터 켜고 전용 프록시는 마지막에 켠다. DHCP가 준비되면 `terraform plan`으로 주소 변화를 확인한다. 변경 사항을 검토해 적용하고 M01의 접속 확인 후 `ansible-playbook site.yml`로 프록시까지 갱신한다.

## 완전히 정리할 때

```bash
pwd
terraform state list
terraform plan -destroy
```

이 폴더에서 만든 `mv-` 도메인과 디스크, seed, 공유 원본, 생성 인벤토리만 삭제하는 계획인지 확인한다. 기존 `default` 네트워크와 풀은 유지한다. 검토 후 `terraform destroy`를 실행한다.

```bash
terraform destroy
terraform state list
virsh -c qemu:///system list --all
virsh -c qemu:///system vol-list default
test ! -e inventory.ini && echo '생성 인벤토리 정리 완료'
```

state가 비고 실습 VM과 볼륨이 사라졌는지 확인한다. 캐시 원본과 SSH 키는 Terraform 관리 대상 밖에 남는다.

---

[← M04 · 순차 배포](../04_Rolling_Update/guideline.md) · [전체 로드맵](../../README.md) · [T06 · 회사 AWS 환경 →](../../00_Terraform/06_AWS/guideline.md)
