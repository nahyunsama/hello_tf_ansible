# T04 · VM을 만들기 전에 준비할 것

**목표** — 호스트의 공용 자원과 앞으로 Terraform이 소유할 자원을 구분하고, 부팅에 필요한 이미지와 SSH 공개키를 준비한다. 모든 명령은 Fedora에서 실행한다.

[공통 준비](../../guideline.md) · 새 Bash에서는 저장소 루트에서 `export ROOT="$PWD"`를 먼저 실행한다. 아래 경로로 이동한 뒤 진행한다.

```bash
cd "${ROOT:?ROOT 설정 필요}"
```

## 1. 연결과 이름 확인

[README의 설치 후 점검](../../README.md#kvm-check)을 마친 다음 실행한다.

```bash
virsh -c qemu:///system list --all
virsh -c qemu:///system net-info default
virsh -c qemu:///system pool-info default
virsh -c qemu:///system vol-list default
free -h
df -h /var/lib/libvirt/images
```

두 `default`는 호스트에 이미 준비된 공용 자원이다. 모두 활성 상태여야 한다. `lab-web01` 이름이나 `lab-web01-`로 시작하는 기존 볼륨이 있으면 소유자를 확인하고 이번 실습용 이름을 따로 정한다. 기존 객체는 삭제하지 않는다.

## 2. 전용 SSH 키 준비

`ls -l ~/.ssh/iac_lab*`으로 기존 키를 살펴본다. 해당 키가 없을 때만 아래를 실행한다. 암호 문구를 설정하고 필요하면 현재 세션의 SSH 에이전트에 키를 추가한다.

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
ssh-keygen -t ed25519 -f ~/.ssh/iac_lab -C iac-lab
ssh-keygen -lf ~/.ssh/iac_lab.pub
```

- `~/.ssh/iac_lab.pub`은 VM에 넣을 공개키다. `~/.ssh/iac_lab`은 호스트에만 두는 개인키다.
- `ssh-add -l`에서 에이전트에 연결할 수 없다고 나오면 Bash에서 `eval "$(ssh-agent -s)"`를 실행한다. 이어 `ssh-add ~/.ssh/iac_lab`을 실행하고 등록된 키의 지문을 확인한다.

암호 문구가 있는 키는 Ansible을 실행할 셸에 등록한다. 새 터미널에서도 목록을 확인한다.

```bash
ssh-add -l
# 에이전트에 연결되지 않을 때만 다음 줄 실행
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/iac_lab
ssh-add -l
```

## 3. 클라우드 이미지 한 번만 받기

[Ubuntu 24.04 LTS 릴리스 목록](https://cloud-images.ubuntu.com/releases/noble/release/)에서 amd64 서버 이미지를 사용한다. 다음은 호스트 캐시에 처음 내려받는 절차다. 재사용할 때는 기존 파일을 덮어쓰지 말고 보관한 체크섬으로 검증한다.

```bash
mkdir -p "$HOME/.cache/iac-lab"
cd "$HOME/.cache/iac-lab" || exit
base=https://cloud-images.ubuntu.com/releases/noble/release
img=ubuntu-24.04-server-cloudimg-amd64.img
curl -fLO "$base/$img"
curl -fLO "$base/SHA256SUMS"
sha256sum -c SHA256SUMS --ignore-missing
qemu-img info "$img"
```

해당 이미지 줄에 `OK`가 출력되고 형식이 `qcow2`인지 확인한다. 실패하면 다운로드와 체크섬 목록이 같은 릴리스인지 다시 확인하고 문제가 해결될 때까지 이미지를 사용하지 않는다. `virtual size`와 실제 `disk size`의 차이도 적는다.

## 준비 상태를 한 번에 확인하기

다음 명령을 Bash에서 실행한다. 실패하면 출력된 항목을 위 절차에서 다시 확인한다. 이미지의 무결성은 앞 단계에서 별도로 검증한다.

```bash
(
  set -e
  for path in /dev/kvm ~/.ssh/iac_lab.pub ~/.cache/iac-lab/ubuntu-24.04-server-cloudimg-amd64.img; do
    test -r "$path" || { echo "읽기 실패 $path"; exit 1; }
  done
  virsh -c qemu:///system net-list --name | grep -Fx default
  virsh -c qemu:///system pool-list --name | grep -Fx default
  echo "장치와 파일 접근, 네트워크와 풀 활성화 확인 완료"
)
```

ISO 생성 도구 경로와 qemu:///system 연결을 확인한다.

```bash
cd "$ROOT"
command -v genisoimage
virsh -c qemu:///system uri
```

## 완료 기준

- [ ] `default` 네트워크와 풀이 모두 활성화되어 있고 VM 한 대를 위한 여유가 있다.
- [ ] 전용 공개키와 검증한 이미지의 절대 경로를 찾을 수 있다.
- [ ] 캐시의 원본과 풀에 만들 실습용 복사본 중 무엇이 `terraform destroy` 후에도 남을지 예측했다.

다음에는 [T05](../05_Libvirt_VM/guideline.md) 폴더로 이동해 시작한다.

---

[← T03 · 모듈과 반복](../03_Modules/guideline.md) · [전체 로드맵](../../README.md) · [T05 · VM 한 대 만들기 →](../05_Libvirt_VM/guideline.md)
