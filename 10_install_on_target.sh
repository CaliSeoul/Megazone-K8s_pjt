#!/usr/bin/env bash
set -euo pipefail

PKG_DIR="${1:-.}"

echo "[0] 네임스페이스 생성"
kubectl create ns demo --dry-run=client -o yaml | kubectl apply -f -
kubectl create ns sfo  --dry-run=client -o yaml | kubectl apply -f -
kubectl create ns ops  --dry-run=client -o yaml | kubectl apply -f -

echo "[1] mysql-secret 생성"
PASS="$(cat "${PKG_DIR}/04_notes/mysql-secret.password.txt")"
kubectl create secret generic -n sfo mysql-secret \
  --from-literal=password="${PASS}" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "[2] 정제된(clean) manifest 적용"
kubectl apply -f "${PKG_DIR}/01_manifests/sfo.core.clean.yaml"              || true
kubectl apply -f "${PKG_DIR}/01_manifests/sfo.backend-code.clean.yaml"      || true

kubectl apply -f "${PKG_DIR}/01_manifests/ops.core.clean.yaml"              || true
kubectl apply -f "${PKG_DIR}/01_manifests/ops.ops-api-code.clean.yaml"      || true

kubectl apply -f "${PKG_DIR}/01_manifests/demo.web-nginx-conf.clean.yaml"   || true
kubectl apply -f "${PKG_DIR}/01_manifests/demo.core.clean.yaml"             || true

echo "[3] MySQL Ready 기다리기"
kubectl rollout status -n sfo deploy/mysql --timeout=180s

echo "[4] DB 복구 (sfo.sql import)"
MYSQL_POD="$(kubectl get pod -n sfo -l app=mysql -o jsonpath='{.items[0].metadata.name}')"
kubectl cp "${PKG_DIR}/03_db/sfo.sql" "sfo/${MYSQL_POD}:/tmp/sfo.sql"
kubectl exec -n sfo "${MYSQL_POD}" -- sh -lc "mysql -uroot -p\"${PASS}\" sfo < /tmp/sfo.sql"

echo "[5] 핵심 Deploy Ready 확인"
kubectl rollout status -n sfo  deploy/backend  --timeout=180s || true
kubectl rollout status -n ops  deploy/ops-api  --timeout=180s || true
kubectl rollout status -n demo deploy/web      --timeout=180s || true

echo
echo "=== 설치 완료 (기본 NodePort 기준) ==="
echo "User UI :  http://<node-ip>:30080/user/"
echo "Admin UI:  http://<node-ip>:30080/admin/"
echo "API(health): http://<node-ip>:30081/healthz"
echo
echo "Ingress(demo.sfo.local)를 사용하려면 INSTALL.md의 Ingress 섹션을 참고하세요."
