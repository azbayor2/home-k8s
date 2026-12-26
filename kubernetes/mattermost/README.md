# Mattermost

<https://infras.rokafcoding.com> — DB 는 [`../postgres`](../postgres/postgres.yaml), 둘 다 네임스페이스 `mattermost`.

```
인터넷 → Cloudflare → 공유기 443 → 192.168.10.210:9443 (Traefik public) → mattermost → postgres
```

## 외부 연결 (한 번만)

1. Cloudflare API 토큰을 봉인해 커밋한다 — [`../secrets/plain.example/cloudflare-api-token.yaml`](../secrets/plain.example/cloudflare-api-token.yaml)
2. 인증서 확인: `kubectl -n mattermost get certificate` 의 READY 가 True
3. 공유기 포트포워딩: 외부 TCP `443` → `192.168.10.210` 의 `9443`
   - 🚨 내부 포트를 443 으로 하지 않는다. ArgoCD 까지 인터넷에 열린다
4. Cloudflare DNS 의 `infras` A 레코드를 집 공인 IP 로 (프록시 켬), SSL/TLS 모드는 **Full (strict)**

## docker compose 에서 데이터 옮기기 (한 번만)

`deployment.yaml` 의 `replicas` 가 0 인 상태에서 한다. 원본은 읽기만 한다.

1. compose 의 DB 폴더 **복사본**을 `postgres:18-alpine` 컨테이너로 띄워 `pg_dump -Fc` 로 덤프한다
2. `postgres-0` 에 `pg_restore --no-owner --exit-on-error` 로 복원한다
3. 임시 파드에 PVC `mattermost` 를 붙여 `volumes/app/mattermost` 의 `config` · `data` · `plugins` 를 같은 이름으로,
   `client/plugins` 는 `client-plugins` 로 복사하고 임시 파드를 지운다
4. `replicas` 를 1 로 바꿔 push 한다

## 알아둘 것

- 자동 백업은 없다. 데이터는 서버 디스크(`/opt/local-path-provisioner`) 한 곳에만 있다
- 음성 통화(Calls)는 연결하지 않았다 (8443 UDP/TCP 가 따로 필요하다)
