# Hello K8s

A tiny HTTP API + Redis stack for learning Kubernetes. One app, every core concept: Deployments, Services, ConfigMap, Secret, Ingress, HPA, rolling updates, namespaces, and multi-cluster.

## What you build

- **HTTP API** (Node.js): endpoints for greeting, health, counter (Redis), config (ConfigMap/Secret), crash, and CPU stress.
- **Redis**: single replica, ClusterIP, password from Secret.
- **Kustomize**: base + overlays for `cluster-a`, `cluster-b`, `dev`, `prod`.

### API endpoints

| Endpoint      | Description |
|---------------|-------------|
| `GET /`       | `Hello from pod {hostname}` |
| `GET /healthz`| Readiness/liveness check (JSON) |
| `GET /counter`| Increment and return value stored in Redis |
| `GET /config` | Config from ConfigMap/Secret (no secrets echoed) |
| `GET /crash`  | Exit process to see pod restart |
| `GET /stress?sec=10` | Spike CPU for HPA testing (default 10s, max 60s) |

## Install, Start, Test, Stop

### Option A: Run on Kubernetes (Kind)

```bash
# 1. Install (one-time)
#    - Docker: https://docs.docker.com/get-docker/
#    - kubectl: https://kubernetes.io/docs/tasks/tools/
#    - Kind: https://kind.sigs.k8s.io/docs/user/quick-start/#installation
chmod +x scripts/*.sh

# 2. Start (create cluster + deploy app)
./scripts/create-cluster.sh cluster-a kind
./scripts/deploy.sh cluster-a
kubectl rollout status deployment/hello-k8s-api -n hello-k8s
kubectl port-forward svc/hello-k8s-api 8080:80 -n hello-k8s &

# 3. Test
curl http://localhost:8080/
curl http://localhost:8080/healthz
curl http://localhost:8080/counter
curl http://localhost:8080/config

# 4. Stop (undeploy app, then delete cluster)
./scripts/undeploy.sh cluster-a
./scripts/delete-cluster.sh cluster-a kind
# Kill port-forward if still running: fg then Ctrl+C, or: pkill -f "port-forward.*hello-k8s-api"
```

### Option B: Run locally (no Kubernetes)

```bash
# 1. Install (one-time)
cd app && npm install && cd ..

# 2. Start (Redis in Docker, API on host)
docker run -d --name hello-k8s-redis -p 6379:6379 redis:7-alpine
REDIS_HOST=localhost REDIS_PORT=6379 PORT=8080 node app/server.js &

# 3. Test
curl http://localhost:8080/
curl http://localhost:8080/healthz
curl http://localhost:8080/counter
curl http://localhost:8080/config

# 4. Stop
pkill -f "node app/server.js"
docker stop hello-k8s-redis && docker rm hello-k8s-redis
```

## Repo layout

```
app/                    # Node.js API + Dockerfile
k8s/
  base/                 # Deployment, Service, ConfigMap, Secret, Ingress, HPA
  overlays/
    cluster-a/          # Cluster A (e.g. Kind/minikube)
    cluster-b/          # Cluster B
    dev/                 # Dev (NodePort)
    prod/                # Prod (LoadBalancer, 2 replicas)
scripts/
  create-cluster.sh     # Create cluster (Kind/minikube/k3d)
  delete-cluster.sh     # Delete cluster
  deploy.sh             # Build image + kustomize apply
  undeploy.sh           # kustomize delete
  switch-context.sh     # Switch kubectl context
```

## Quick start

1. **Create a cluster and deploy**
   ```bash
   chmod +x scripts/*.sh
   ./scripts/create-cluster.sh cluster-a kind
   ./scripts/deploy.sh cluster-a
   ```

2. **Wait for rollout and port-forward**
   ```bash
   kubectl rollout status deployment/hello-k8s-api -n hello-k8s
   kubectl port-forward svc/hello-k8s-api 8080:80 -n hello-k8s
   ```

3. **Call the API**
   ```bash
   curl http://localhost:8080/
   curl http://localhost:8080/healthz
   curl http://localhost:8080/counter
   curl http://localhost:8080/config
   ```

## How to test — all functionalities

Assume the API is reachable at `http://localhost:8080` (e.g. after `kubectl port-forward svc/hello-k8s-api 8080:80 -n hello-k8s`). Set once:

```bash
export BASE=http://localhost:8080
```

### 1. Greeting and hostname

```bash
curl -s $BASE/
# Example: "Hello from pod (cluster-a) hello-k8s-api-7d8b9c-x2k4m"
```

Call several times; with multiple replicas you may see different hostnames (pod names).

### 2. Health (readiness/liveness)

```bash
curl -s $BASE/healthz | jq .
# Example: {"status":"ok","hostname":"hello-k8s-api-...","ts":"2025-02-02T..."}
```

Used by Kubernetes for readiness and liveness probes.

### 3. Counter (Redis)

```bash
curl -s $BASE/counter
# Example: {"counter":1,"hostname":"hello-k8s-api-..."}
curl -s $BASE/counter
# Example: {"counter":2,"hostname":"..."}
```

Counter is shared across all API pods via Redis. Increment a few times to confirm.

### 4. Config (ConfigMap + Secret)

```bash
curl -s $BASE/config | jq .
# Example: GREETING, ENV_NAME, REDIS_HOST, REDIS_PORT, PORT, hostname (no REDIS_PASSWORD)
```

Verifies that GREETING and ENV_NAME come from the overlay ConfigMap; REDIS_* from deployment/env (password not echoed).

### 5. Crash (pod restart)

Triggers process exit so the pod is restarted by K8s.

```bash
# Terminal 1: watch pods
kubectl get pods -n hello-k8s -l app=hello-k8s-api -w

# Terminal 2: trigger crash
curl -s $BASE/crash
# Response: "Exiting in 1s..." then pod goes CrashLoopBackOff / Restarting, then Running again
```

Confirm in `kubectl get pods` or `kubectl describe pod -n hello-k8s -l app=hello-k8s-api` that the pod restarted (RESTARTS incremented).

### 6. Stress (HPA / CPU scaling)

Spikes CPU so the Horizontal Pod Autoscaler can scale the deployment.

```bash
# Terminal 1: watch HPA and pods
watch -n 2 'kubectl get hpa -n hello-k8s; echo; kubectl get pods -n hello-k8s -l app=hello-k8s-api'

# Terminal 2: run stress for ~30 seconds (adjust sec= as needed, max 60)
curl -s "$BASE/stress?sec=30" &
# After a while, HPA should show increased CPU % and REPLICAS may go from 1 toward 5
```

Stop with `pkill -f "curl.*stress"` if needed. After stress ends, replicas may scale back down.

### 7. Multiple replicas (load balancing + shared counter)

```bash
kubectl scale deployment/hello-k8s-api -n hello-k8s --replicas=3
kubectl rollout status deployment/hello-k8s-api -n hello-k8s

# Hit / multiple times — different hostnames show load is spread
for i in 1 2 3 4 5; do curl -s $BASE/; echo; done

# Counter is shared (Redis)
curl -s $BASE/counter
curl -s $BASE/counter
```

### 8. ConfigMap change (rolling update)

Change the greeting, redeploy, and verify:

```bash
# Edit overlay config (e.g. k8s/overlays/cluster-a/configmap-patch.yaml): set GREETING to "Hi from pod"
./scripts/deploy.sh cluster-a
kubectl rollout status deployment/hello-k8s-api -n hello-k8s
curl -s $BASE/
# Should show new message (e.g. "Hi from pod ...")
```

### 9. Rollback

```bash
kubectl rollout undo deployment/hello-k8s-api -n hello-k8s
kubectl rollout status deployment/hello-k8s-api -n hello-k8s
curl -s $BASE/
# Back to previous greeting
```

### One-liner smoke test (all main endpoints)

```bash
export BASE=http://localhost:8080
echo "GET /";       curl -s $BASE/
echo "GET /healthz"; curl -s $BASE/healthz | head -c 80; echo
echo "GET /counter"; curl -s $BASE/counter
echo "GET /config";  curl -s $BASE/config | head -c 120; echo
```

Skip `/crash` and `/stress` in automated scripts; use those manually as above.

## Learning checklist

Use this app to practice:

- [ ] **Create / delete cluster** — `create-cluster.sh`, `delete-cluster.sh`
- [ ] **Switch contexts** — `switch-context.sh`, `kubectl config get-contexts`
- [ ] **Apply / delete manifests** — `deploy.sh`, `undeploy.sh`, raw `kubectl apply -k`
- [ ] **Scale deployment** — `kubectl scale deployment/hello-k8s-api -n hello-k8s --replicas=3`
- [ ] **Rollout status & rollback** — `kubectl rollout status`, `kubectl rollout undo deployment/hello-k8s-api -n hello-k8s`
- [ ] **Port-forward vs Service** — `kubectl port-forward` vs NodePort/LoadBalancer/Ingress
- [ ] **ConfigMap/Secret updates** — edit `k8s/base/configmap.yaml` or overlay, re-apply, restart or rely on rollout
- [ ] **Readiness/liveness** — hit `/healthz`, then `/crash` and watch pod restart
- [ ] **Resource requests/limits** — see `api-deployment.yaml` and `redis-deployment.yaml`
- [ ] **Namespace separation** — deploy to `hello-k8s`; create other namespaces and compare
- [ ] **Ingress** — base includes Ingress (nginx); install Ingress controller and route `/` to API
- [ ] **HPA** — call `/stress?sec=30`, watch `kubectl get hpa -n hello-k8s` and replicas
- [ ] **Multi-cluster** — deploy same overlay to cluster-a and cluster-b, compare with `switch-context.sh`

## Multi-cluster practice

```bash
# Cluster A
./scripts/create-cluster.sh cluster-a kind
./scripts/deploy.sh cluster-a
# Test, then upgrade only A (e.g. change overlay and redeploy)

# Cluster B
./scripts/create-cluster.sh cluster-b kind
./scripts/deploy.sh cluster-b
# Test

# Compare
./scripts/switch-context.sh   # list contexts
./scripts/switch-context.sh kind-cluster-a
kubectl get pods -n hello-k8s
./scripts/switch-context.sh kind-cluster-b
kubectl get pods -n hello-k8s

# Tear down B, recreate, redeploy
./scripts/delete-cluster.sh cluster-b kind
./scripts/create-cluster.sh cluster-b kind
./scripts/deploy.sh cluster-b
```

## Ingress

Base Ingress assumes an Ingress controller (e.g. [ingress-nginx](https://kubernetes.github.io/ingress-nginx/deploy/)). On Kind, load the controller and optionally map a host (e.g. `hello-k8s.local`) to the node.

```bash
# Example: Kind + ingress-nginx
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait -n ingress-nginx --for=condition=ready pod -l app.kubernetes.io/component=controller --timeout=120s
# Then curl http://localhost (default Kind http port) or set host in Ingress and /etc/hosts
```

## Requirements

- Docker
- Node.js 18+ (for local run of `app/`)
- kubectl
- kubectl (built-in kustomize: `kubectl apply -k`)
- One of: [Kind](https://kind.sigs.k8s.io/), [minikube](https://minikube.sigs.k8s.io/), or [k3d](https://k3d.io/)

## License

MIT
