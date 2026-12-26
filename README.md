# home-k8s

집 서버 쿠버네티스를 GitOps 로 관리하는 저장소. ArgoCD 가 `main` 브랜치를 보고 클러스터에 반영한다.
환경은 하나뿐이다 (dev / prod 구분 없음).

🚨 **이 저장소는 public 이다.** 평문 Secret · kubeconfig 를 커밋하지 않는다.

## 구조

```
집 내부망 → 192.168.10.210:80·443 ─┐
                                   ├→ Traefik → Ingress → Service → Pod
인터넷 → 공유기 443 → …210:9443 ───┘  (public 입구를 켠 Ingress 만)

bootstrap/root.yaml → applications/*.yaml → 각 폴더의 values · yaml
```

| 폴더 (`kubernetes/`) | 무엇 | 형식 | 자동 sync |
| --- | --- | --- | --- |
| `bootstrap/` | `root` Application — `applications/` 를 감시한다. 처음 한 번만 `kubectl apply` | yaml | O |
| `applications/` | ArgoCD Application 정의만 둔다. **일반 리소스를 넣지 않는다** | yaml | (root) |
| `argocd/` | ArgoCD 자신 — `argocd.home.arpa` | helm values | O |
| `cilium/` | 클러스터 네트워크 (CNI) | helm values | **X (수동)** |
| `metallb/` | LoadBalancer IP 할당 | helm values | O |
| `metallb-config/` | 나눠 줄 IP 대역 `192.168.10.210-219` | yaml | O |
| `traefik/` | HTTP(S) 진입점 | helm values | O |
| `cert-manager/` `certificates/` | 인증서 발급 (Let's Encrypt, Cloudflare DNS-01) | helm values · yaml | O |
| `postgres/` `mattermost/` | Mattermost — [`mattermost/README.md`](kubernetes/mattermost/README.md) | yaml | O |
| `secrets/` | 봉인한 비밀값 (SealedSecret) — [`secrets/README.md`](kubernetes/secrets/README.md) | yaml | O |

metrics-server · sealed-secrets · local-path-provisioner 는 설정이 거의 없어 폴더 없이 `applications/` 의 파일만 있다.

## 처음 한 번 하는 일

🚨 기본 kubectl 컨텍스트가 다른 클러스터일 수 있다. **항상 먼저** 홈 클러스터로 바꾸고 확인한다.

```bash
export KUBECONFIG=~/.kube/home-kubeconfig
kubectl get nodes          # home-server 한 대만 보여야 한다
```

1. 이 저장소를 `main` 에 push 한다 (ArgoCD 는 GitHub 의 내용을 읽는다)
2. ArgoCD 를 설치한다 — 버전은 `applications/argocd.yaml` 의 `targetRevision` 과 같게

   ```bash
   helm repo add argo https://argoproj.github.io/argo-helm
   helm install argo-cd argo/argo-cd --version 10.20.14 \
     -n argocd --create-namespace -f kubernetes/argocd/values.yaml --wait
   ```

3. root 를 적용한다 — 이후로는 ArgoCD 가 자신을 포함해 전부 관리한다

   ```bash
   kubectl apply -f kubernetes/bootstrap/root.yaml
   kubectl -n argocd get applications
   ```

4. 내부 DNS(또는 접속할 PC 의 `/etc/hosts`)에 `192.168.10.210 argocd.home.arpa` 를 등록하고 <https://argocd.home.arpa> 에 접속한다
   - 아이디는 `admin`, 비밀번호는 아래 명령으로 본다. 로그인해서 바꾼 뒤 이 Secret 은 지운다
   - 자체 서명 인증서라 브라우저 경고가 뜬다. `http://` 는 열지 않았다 (404)

   ```bash
   kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
   ```

5. sealed-secrets 가 뜨면 개인키를 백업한다 — [`secrets/README.md`](kubernetes/secrets/README.md)

DNS 없이 보려면: `kubectl -n argocd port-forward svc/argo-cd-argocd-server 8080:80` → <http://localhost:8080>

## 앱 추가

1. `kubernetes/<앱>/` 에 yaml(또는 helm `values.yaml`)을 둔다
2. `kubernetes/applications/<앱>.yaml` 을 만든다 — 일반 yaml 은 `metallb-config.yaml`, helm 차트는 `traefik.yaml` 을 본뜬다
3. `main` 에 push 한다

Ingress 는 기본으로 집 안에서만 열린다. 인터넷에 공개할 때만 `mattermost/ingress.yaml` 처럼 `router.entrypoints` 에 `public` 을 넣는다.

## 알아둘 것

- 이 저장소가 관리하는 helm 릴리스에 `helm upgrade` 를 직접 하지 않는다. 버전은 `targetRevision`, 설정은 `values.yaml` 을 고친다
- 기반 구성 요소의 Application 에는 finalizer 가 없다 — Application 을 지워도 실제 리소스는 남는다. 앱까지 지우려면 리소스도 따로 지운다
- Cilium 은 처음에 `OutOfSync` 로 보일 수 있다. Sync 하면 에이전트가 재시작될 수 있으니 diff 를 먼저 본다
