# 07_k3s-cluster: 종합 — k3s 클러스터를 코드로 만들기 ⭐

지금까지 배운 것을 전부 써서 **쿠버네티스 클러스터**를 코드로 찍어낸다. Terraform으로 VM 3대를 만들고, Ansible로 k3s를 설치해서 노드를 서로 연결한 뒤, 노트북의 `kubectl`로 접속한다. 마지막에는 [hello_k8s](../../hello_k8s/README.md)에서 minikube로 했던 실습을 이 클러스터 위에서 다시 돌린다.

> 🖥️ Terraform 부분은 06을 복사해서 VM 목록과 (🅲) 보안 그룹만 바꾸고, Ansible 부분은 새 role(`k3s_server`, `k3s_agent`)을 만든다.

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
├── guideline.md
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

👉 자세한 내용은 [guideline.md](guideline.md)
