# 비밀값 (SealedSecret)

평문 Secret 을 클러스터의 공개키로 봉인한 파일만 커밋한다. 푸는 개인키는 클러스터 안에만 있다.

| 위치 | 무엇 | 커밋 |
| --- | --- | --- |
| `plain/` | 평문 Secret | **X** (gitignore) |
| `plain.example/` | 평문 Secret 의 틀 | O |
| `*.yaml` | 봉인된 SealedSecret — ArgoCD 가 적용한다 | O |

## 만들기 · 바꾸기

sealed-secrets 컨트롤러가 떠 있어야 한다.

```bash
cd kubernetes/secrets
mkdir -p plain && cp plain.example/example.yaml plain/my-app.yaml
# plain/my-app.yaml 의 이름 · 네임스페이스 · 값을 채운다
./seal.sh plain/my-app.yaml
git add my-app.yaml
```

- 이름이나 네임스페이스를 바꾸면 다시 봉인해야 한다 (암호문이 둘에 묶여 있다)
- 한 파일에 Secret 하나만 둔다

## 🚨 개인키 백업

클러스터를 새로 만들었을 때 이 키가 없으면 커밋해 둔 SealedSecret 을 **하나도 풀 수 없다**.
키는 30일마다 새로 추가되니 (예전 키도 남는다) 가끔 다시 백업한다.

```bash
export KUBECONFIG=~/.kube/home-kubeconfig
(umask 077; kubectl -n kube-system get secret \
  -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/home-sealed-secrets-key.yaml)
```

파일은 비밀번호 관리자 같은 안전한 곳으로 옮기고 지운다. 저장소에 넣지 않는다.
복구할 때는 이 파일을 `kubectl apply -f` 하고 컨트롤러를 재시작한다 (`kubectl -n kube-system rollout restart deploy/sealed-secrets-controller`).
