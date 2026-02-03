# ========================================
# SFO Project Deployment Sequence
# ========================================

# [Prerequisites]
# 1. Prepare a Kubernetes cluster (1 Master + 3 Workers)
# 2. Install kubectl and verify cluster connection
kubectl cluster-info
kubectl get nodes

# 3. Install Ingress-Nginx Controller
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.8.1/deploy/static/provider/baremetal/deploy.yaml

# 4. Install Local-Path Provisioner (for dynamic PV)
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.24/deploy/local-path-storage.yaml

# 5. Install Metrics Server (required for HPA)
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# ========================================
# [Step 1] Create Namespaces
# ========================================
kubectl create namespace demo
kubectl create namespace sfo  
kubectl create namespace ops

# ========================================
# [Step 2] Create Secret (MySQL Password)
# ========================================
# NOTE: This script assumes you have created the password file as per the README.md
MYSQL_PASSWORD=$(cat 04_notes/mysql-secret.password.txt)
kubectl create secret generic mysql-secret \
  --from-literal=password="${MYSQL_PASSWORD}" \
  -n sfo

# ========================================
# [Step 3] Sanitize YAML (Remove Metadata)
# ========================================
# This step is automated in 10_install_on_target.sh, but can be run manually.
python3 sanitize_yaml.py 01_manifests/sfo.core.yaml 01_manifests/sfo.core.clean.yaml
# ... (and so on for other files)

# ========================================
# [Step 4] Deploy SFO Namespace (Backend + MySQL)
# ========================================
# 4-1. MySQL StatefulSet + Backend Deployment
kubectl apply -f 01_manifests/sfo.core.clean.yaml

# 4-2. Backend Source Code (ConfigMap)
kubectl apply -f 01_manifests/sfo.backend-code.clean.yaml

# 4-3. Wait for MySQL to be Ready (max 3 mins)
kubectl rollout status statefulset/mysql-replica -n sfo --timeout=180s

# 4-4. Restore MySQL Data (13,000+ rides)
MYSQL_POD=$(kubectl get pod -n sfo -l app=mysql-replica -o jsonpath='{.items[0].metadata.name}')
kubectl cp 03_db/SFO_HANDOVER_DB_20260108-080559.sql sfo/${MYSQL_POD}:/tmp/dump.sql
kubectl exec -n sfo ${MYSQL_POD} -- mysql -uroot -p"${MYSQL_PASSWORD}" sfo < /tmp/dump.sql

# 4-5. Verify Backend is Ready
kubectl rollout status deployment/backend -n sfo --timeout=180s

# ========================================
# [Step 5] Deploy OPS Namespace (Monitoring)
# ========================================
# 5-1. OPS API + ServiceAccount + RBAC
kubectl apply -f 01_manifests/ops.core.clean.yaml

# 5-2. OPS API Source Code (ConfigMap)
kubectl apply -f 01_manifests/ops.ops-api-code.clean.yaml

# 5-3. Verify OPS API is Ready
kubectl rollout status deployment/ops-api -n ops --timeout=180s

# ========================================
# [Step 6] Deploy DEMO Namespace (Web Frontend)
# ========================================
# 6-1. Nginx ConfigMap + Web Deployment
kubectl apply -f 01_manifests/demo.web-nginx-conf.clean.yaml
kubectl apply -f 01_manifests/demo.core.clean.yaml

# 6-2. Verify Web is Ready
kubectl rollout status deployment/web -n demo --timeout=180s

# ========================================
# [Step 7] Verify Access
# ========================================
# Access via NodePort (accessible from any Worker Node IP)
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[0].address}')
echo "User UI:  http://${NODE_IP}:30080/user/"
echo "Admin UI: http://${NODE_IP}:30080/admin/"
echo "Backend:  http://${NODE_IP}:30081/healthz"
echo "OPS API:  http://${NODE_IP}:30082/healthz"

# Access via Ingress (domain-based)
echo "192.168.227.131  demo.sfo.local" | sudo tee -a /etc/hosts
echo "Ingress User UI:  http://demo.sfo.local/user"
echo "Ingress Admin UI: http://demo.sfo.local/admin"

# ========================================
# [Step 8] Check Status
# ========================================
# Pod status
kubectl get pods -n demo
kubectl get pods -n sfo
kubectl get pods -n ops

# HPA status
kubectl get hpa -n sfo
kubectl get hpa -n ops

# Service status
kubectl get svc -A | grep -E 'demo|sfo|ops'

# Ingress status
kubectl get ingress -n demo

# ========================================
# [Complete] Deployment Finished ✅
# ========================================

