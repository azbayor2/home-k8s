#!/usr/bin/env bash
# plain/*.yaml(평문 Secret) → ./*.yaml(SealedSecret) 로 봉인한다
#
#   ./seal.sh                    plain/ 의 파일 전부
#   ./seal.sh plain/my-app.yaml  하나만
#
# 봉인할 때마다 암호문이 새로 만들어지므로 바꾼 파일만 골라서 봉인하는 게 좋다.
#
# 다른 클러스터의 키로 봉인하면 풀리지 않는다 — 그래서 kubectl 의 현재 컨텍스트와 상관없이
# 홈 클러스터의 kubeconfig 를 직접 쓴다. 다른 위치면: HOME_KUBECONFIG=<경로> ./seal.sh
set -euo pipefail
cd "$(dirname "$0")"

kubeconfig="${HOME_KUBECONFIG:-$HOME/.kube/home-kubeconfig}"
expected_server="https://k8s.home.arpa:6443"

server="$(kubectl --kubeconfig "$kubeconfig" config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
if [ "$server" != "$expected_server" ]; then
  echo "에러: 홈 클러스터가 아니다 — $server ($kubeconfig)" >&2
  exit 1
fi
echo "봉인 대상 클러스터: $server"

if [ "$#" -gt 0 ]; then
  files=("$@")
else
  shopt -s nullglob
  files=(plain/*.yaml)
fi

if [ "${#files[@]}" -eq 0 ]; then
  echo "봉인할 파일이 없다 — plain.example/ 을 참고해 plain/ 에 만든다" >&2
  exit 1
fi

for f in "${files[@]}"; do
  if grep -q 'CHANGE_ME' "$f"; then
    echo "건너뜀: $f — 예시 값(CHANGE_ME)이 남아 있다" >&2
    continue
  fi
  # SealedSecret 은 네임스페이스에 묶인다 — 비어 있으면 엉뚱한 네임스페이스로 봉인되니 막는다
  if ! grep -qE '^  namespace: *"?[^"[:space:]]+' "$f"; then
    echo "에러: $f — metadata.namespace 가 비어 있다" >&2
    exit 1
  fi
  out="$(basename "$f")"
  # 실패했을 때 기존 봉인 파일이 빈 파일로 덮이지 않게 임시 파일에 먼저 쓴다
  kubeseal --kubeconfig "$kubeconfig" \
    --controller-name sealed-secrets-controller --controller-namespace kube-system \
    --format yaml < "$f" > "$out.tmp"
  mv "$out.tmp" "$out"
  echo "봉인: $f → $out"
done
