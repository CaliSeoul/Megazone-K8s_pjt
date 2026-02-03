# SFO Kubernetes Project - Installation Guide

This package contains the complete deployment assets for the SFO (San Francisco Ops) project, a demo application running on Kubernetes.

## 📦 Project Structure

`k8s-mysql-ha-project/`
├── 01_manifests/       # Kubernetes YAML (Deployment, Service, Ingress, ConfigMap, etc.)
├── 02_html/            # Admin/User UI static HTML/JS files
├── 03_db/              # MySQL dump and external VM configuration info
├── 04_notes/           # Notes, including a template for the MySQL password
├── README.md           # This guide
├── sanitize_yaml.py    # YAML sanitizing script (for removing runtime metadata)
└── 10_install_on_target.sh # Automated installation script

---

## 🚀 Quick Install (3 Steps)

### Step 1: Prerequisites

- A working Kubernetes cluster (Master + Worker nodes).
- `kubectl` configured to connect to your cluster.
- A dynamic storage provisioner like `local-path` StorageClass installed.
- Python 3.x and PyYAML library.

```bash
# Install PyYAML (Example for Ubuntu/Debian)
sudo apt install python3-yaml -y
```

### Step 2: Sanitize YAML files
The original YAML files were collected from a running cluster and may contain runtime metadata (e.g., `uid`, `resourceVersion`) that can cause errors if applied directly.

Run the following commands to generate cleaned `.clean.yaml` files.

```bash
cd k8s-mysql-ha-project

python3 sanitize_yaml.py 01_manifests/demo.core.yaml \
    01_manifests/demo.core.clean.yaml

python3 sanitize_yaml.py 01_manifests/demo.web-nginx-conf.yaml \
    01_manifests/demo.web-nginx-conf.clean.yaml

python3 sanitize_yaml.py 01_manifests/sfo.core.yaml \
    01_manifests/sfo.core.clean.yaml

python3 sanitize_yaml.py 01_manifests/sfo.backend-code.yaml \
    01_manifests/sfo.backend-code.clean.yaml

python3 sanitize_yaml.py 01_manifests/ops.core.yaml \
    01_manifests/ops.core.clean.yaml

python3 sanitize_yaml.py 01_manifests/ops.ops-api-code.yaml \
    01_manifests/ops.ops-api-code.clean.yaml
```

### Step 3: Run Automated Installer
**Before running, create the MySQL password file:**
```bash
# Create the password file that the script expects.
# Replace 'your_strong_password' with your actual desired password.
echo "your_strong_password" > 04_notes/mysql-secret.password.txt
```

Now, run the script:
```bash
chmod +x 10_install_on_target.sh
./10_install_on_target.sh .
```
**What this script does:**
1. Creates namespaces: `demo`, `sfo`, `ops`.
2. Creates the `mysql-secret` from the password file you just created.
3. Applies all sanitized YAML manifests (Deployments, Services, ConfigMaps, Ingress, PVC, HPA).
4. Waits for the MySQL Pod to become ready.
5. Restores the database from the dump file in `03_db/` (over 13,000 ride records).
6. Waits for Backend, Ops-API, and Web pods to become ready.
7. Prints the final access URLs.

Example output:
```text
=== Installation Complete (based on NodePort) ===
User UI :  http://<node-ip>:30080/user/
Admin UI:  http://<node-ip>:30080/admin/
API(health): http://<node-ip>:30081/healthz
```

### 🔍 Verify Installation

**Check Pod Status:**
```bash
kubectl get pods -n demo
kubectl get pods -n sfo
kubectl get pods -n ops
```
*Expected Status:*
- `demo` namespace: `web` pod should be `Running`.
- `sfo` namespace: `backend` and `mysql-replica` pods should be `Running`.
- `ops` namespace: `ops-api` pod should be `Running`.

**Check Ingress:**
```bash
kubectl get ingress -n demo
```

### 🌐 Accessing via Ingress (Domain Name)

1.  **Find Ingress Controller IP:**
    ```bash
    kubectl get svc -n ingress-nginx
    ```
    Note the `EXTERNAL-IP` or a Worker Node's IP (e.g., `192.168.227.131`).

2.  **Edit your `/etc/hosts` file:**
    On your local machine (not the server), edit the hosts file.
    - Linux/Mac: `sudo vi /etc/hosts`
    - Windows: `notepad C:\Windows\System32\drivers\etc\hosts`

    Add the following line:
    ```text
    192.168.227.131  demo.sfo.local
    ```

3.  **Access in Browser:**
    - User UI: `http://demo.sfo.local/user`
    - Admin UI: `http://demo.sfo.local/admin`

---
## 📂 Key File Descriptions

| File/Folder                           | Description                                           |
| ------------------------------------- | ----------------------------------------------------- |
| `01_manifests/*.clean.yaml`           | Sanitized Kubernetes manifests (ready to apply).      |
| `02_html/admin_index.html`            | Admin Dashboard SPA.                                  |
| `02_html/user_index.html`             | User Ride Management UI.                              |
| `03_db/SFO_HANDOVER_DB...*.sql`       | MySQL schema + data dump (13,000+ rides).             |
| `04_notes/mysql-secret.password.txt.template` | A template for the MySQL root password.       |
| `sanitize_yaml.py`                    | Script to clean metadata from YAML files.             |
| `10_install_on_target.sh`             | The main automated installation script.               |

---

## ⚠️ Troubleshooting

-   **MySQL Dump Import Fails (1045 Access Denied):**
    -   **Cause:** The password in `04_notes/mysql-secret.password.txt` does not match the actual MySQL root password.
    -   **Solution:** Re-create the secret or re-initialize the MySQL pod (requires deleting the PersistentVolumeClaim).
-   **Pods Stuck in `Pending`:**
    -   **Cause:** The PersistentVolumeClaim (PVC) is not getting bound.
    -   **Check:** `kubectl get pvc -n sfo`
    -   **Solution:** Verify your StorageClass (e.g., `local-path`) is installed and working correctly.
-   **Cannot Access via Ingress:**
    -   **Cause:** The `ingress-nginx` controller is not installed or running.
    -   **Check:** `kubectl get pods -n ingress-nginx`
    -   **Solution:** Try accessing via NodePort first to confirm the app is working (`http://<node-ip>:30080/user`).
