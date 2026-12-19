# Wisecow

Wisecow serves a random fortune with `cowsay` over HTTP on port `4499`.

## Run locally

Install `fortune-mod`, `cowsay`, and `netcat-openbsd`, then run:

```bash
./wisecow.sh
```

Open `http://localhost:4499`.

![Wisecow](https://github.com/nyrahul/wisecow/assets/9133227/8d6bfde3-4a5a-480e-8d55-3fef60300d98)

## Container

Build and run the container with Docker:

```bash
docker build -t wisecow .
docker run --rm -p 4499:4499 wisecow
```

The image runs as an unprivileged user.

## Kubernetes and TLS

The manifests in `k8s/` create a two-replica Deployment and an internal
ClusterIP Service. External access is provided by an NGINX Ingress that
redirects HTTP to HTTPS and terminates TLS using the `wisecow-tls` Secret.
Install an NGINX Ingress controller and point your DNS record at its external
address. Change `wisecow.example.com` in `k8s/ingress.yaml` to your hostname.

Create the namespace and TLS Secret using a certificate for that hostname:

```bash
kubectl apply -f k8s/namespace.yaml
kubectl -n wisecow create secret tls wisecow-tls \
  --cert=fullchain.pem \
  --key=privkey.pem
kubectl apply -f k8s/
```

The deployment uses `ghcr.io/hari-haran1788/wisecow`. The GitHub Actions
workflow publishes a commit-SHA tag and `latest` to GHCR on pushes to `main`
and version tags. Make the GHCR package public for unauthenticated cluster
pulls, or configure an image pull Secret in the Deployment.

### Optional continuous deployment

The workflow deploys successful builds from `main` when the repository
variable `ENABLE_DEPLOYMENT` is set to `true`. Add a repository Actions secret
named `KUBE_CONFIG_B64` containing the base64-encoded kubeconfig for the target
cluster. Provision the `wisecow` namespace and its `wisecow-tls` Secret before
enabling deployment. Ensure that the kubeconfig has permission to manage the
Deployment, Service, and Ingress in that namespace.

## Operational scripts

Problem Statement 2 is addressed with two Bash scripts:

* `scripts/system-health-monitor.sh` samples CPU usage, memory usage, root
  filesystem usage, and running process count. Defaults alert above 80% CPU,
  80% memory, 80% disk, or 300 processes. Override thresholds with
  `CPU_THRESHOLD`, `MEMORY_THRESHOLD`, `DISK_THRESHOLD`, and
  `PROCESS_THRESHOLD`; `SAMPLE_INTERVAL` sets the CPU sampling period in
  seconds. Alerts are written to stderr and optionally appended to the file
  specified by `ALERT_LOG`. The script exits with status 1 if any threshold
  is exceeded.

  ```bash
  ALERT_LOG=/var/log/system-health.log scripts/system-health-monitor.sh
  ```

* `scripts/application-health-checker.sh` follows redirects and reports an
  application as up only when it receives a successful 2xx HTTP status.
  Provide an optional timeout in seconds (default: 10). It exits 0 when up,
  1 when down, and 2 for invalid usage or a missing dependency.

  ```bash
  scripts/application-health-checker.sh https://wisecow.example.com 5
  ```
