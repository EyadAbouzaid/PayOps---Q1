# PayOps Platform

An end-to-end payment orchestration, e-commerce, and Kubernetes GitOps platform. This umbrella repository consolidates the three core repositories as Git submodules:

| Repository | Upstream | Purpose | Core Stack |
| :--- | :--- | :--- | :--- |
| **[`PayOps`](PayOps)** | [`MohamedTantawey/PayOps`](https://github.com/MohamedTantawey/PayOps.git) | Payment Orchestration & Control Plane (multi-PSP routing, PCI vault, billing, PDF invoicing, webhooks, hosted checkout) | Node.js 20+, Express 4, React 18 + Vite, PostgreSQL 16, Redis 7 |
| **[`Payops-ecommerce`](Payops-ecommerce)** | [`abdalrhman-mostafa/Payops-ecommerce`](https://github.com/abdalrhman-mostafa/Payops-ecommerce.git) | Microservices E-Commerce Storefront & Financial Backend (storefront, BFF, double-entry ledger, identity, worker) | Next.js 15, TypeScript, Prisma, PostgreSQL 16, OpenTelemetry |
| **[`payops-gitops`](payops-gitops)** | [`abdalrhman-mostafa/payops-gitops`](https://github.com/abdalrhman-mostafa/payops-gitops.git) | Kubernetes GitOps CD & Cluster Operations (Argo CD App-of-Apps, Kustomize overlays, Helm add-ons, Ansible bootstraps) | Kubernetes, Argo CD, Kustomize, Helm, External Secrets Operator, Ansible |

---

## Platform Architecture

```mermaid
flowchart LR
    User["Customer / Merchant Browser"] -->|"/ , /products, /cart, /admin"| Ing["ingress-nginx"]
    User -->|"/payops , /checkout/:intentId"| Ing

    subgraph Ecom["Payops-ecommerce (namespace: ecommerce)"]
        Web["web (Next.js Storefront & BFF :3000)"]
        Identity["identity (Auth, Session, Cart :3200)"]
        Commerce["commerce (Orders, Ledger, Outbox :3000)"]
        EcomWorker["worker (Maintenance Cron)"]
        CommerceDB[("commerce-db (Postgres 16)")]
        IdentityDB[("identity-db (Postgres 16)")]

        Web -->|"x-service-token"| Identity
        Web -->|"x-service-token"| Commerce
        Identity --> IdentityDB
        Commerce --> CommerceDB
        EcomWorker -->|"/api/internal/maintenance"| Commerce
    end

    subgraph PayOpsNS["PayOps Control Plane (namespace: payops-control)"]
        PayOpsFE["frontend (Control Center & Hosted Checkout :80)"]
        PayOpsBE["backend (API Gateway & Routing Engine :3000)"]
        PayOpsWorker["worker (BRPOP & Streams :3001)"]
        MockPSP["mock-psp (MockStripe :4001 / MockPaymob :4002)"]
        PayOpsDB[("postgres (Postgres 16)")]
        Redis[("redis (Redis 7)")]

        PayOpsFE -->|"/api, /status, /health"| PayOpsBE
        PayOpsBE --> PayOpsDB
        PayOpsBE --> Redis
        PayOpsBE -->|"HTTP Charges / Refunds"| MockPSP
        PayOpsWorker --> Redis
        PayOpsWorker --> PayOpsDB
    end

    Ing --> Web
    Ing --> PayOpsFE
    Ing --> PayOpsBE

    Commerce -->|"POST /api/payments"| PayOpsBE
    Web -->|"GET /api/invoices/orders/:id/invoice"| PayOpsBE
    PayOpsWorker -->|"Signed Webhook (X-PayOps-Signature)"| Commerce
```

### End-to-End Checkout & Settlement Flow

1. **Checkout Initiation**: A customer checks out in `Payops-ecommerce` (`web` → `commerce`). `commerce` calls `POST ${GATEWAY_URL}/api/payments` (`confirm: false`, `Idempotency-Key`, `return_url`, `cancel_url`) and redirects the browser to `${GATEWAY_PUBLIC_URL}${intent.pay_path}`.
2. **Hosted Checkout & Smart Routing**: `PayOps` (`frontend` → `backend`) tokenizes the card in its AES-256-GCM PCI vault (`vault_tokens`) and runs the active routing algorithm (`single`, `priority`, `volume_split`, or `rule`) across configured connectors (`MockStripe`, `MockPaymob`). Gateway Status Mapping (GSM) aborts on hard declines and fails over on soft declines or 5xx/timeouts.
3. **Async Webhooks & Invoicing**: `PayOps` `backend` pushes jobs onto Redis (`payops:jobs:queue`) and analytics events onto Redis Streams (`payops:analytics:test` / `payops:analytics:live`). `PayOps` `worker` pops jobs via `BRPOP` to generate PDF invoices (PDFKit) and deliver HMAC-SHA256-signed webhooks (`X-PayOps-Signature`, `X-PayOps-Timestamp`).
4. **Order Settlement & Invoice Download**: `commerce` verifies the webhook signature at `POST /api/webhooks/payops`, marks the order settled, posts double-entry `LedgerEntry` rows, and emits cart-cleanup outbox events. Customers can then download their PDF invoice from `/checkout/success` via `web`'s `/api/invoice` proxy.

---

## Repository Breakdown

### 1. [`PayOps`](PayOps) — Payment Orchestration & Control Plane

A Yarn workspaces monorepo (`payops-monorepo`) containing four application packages, SQL migrations (`001_merchants.sql`–`012_checkout_sessions.sql` + `seed.sql`), Docker Compose orchestration, and a `Jenkinsfile` CI pipeline:

- **`@payops/backend` (`PayOps/backend`)**: Express 4 API gateway & payment engine (`:3000` in Docker / `:3100` in `.env.example`). Provides API key auth (`sk_test_` / `sk_live_`) with `x-payops-mode` isolation and RBAC (`bcryptjs` + Redis cache), AES-256-GCM card vaulting, `SELECT ... FOR UPDATE` payment state machine, smart routing & GSM failover, idempotency, PII masking, Swagger UI (`/api-docs`), and Prometheus metrics (`/metrics`).
- **`@payops/worker` (`PayOps/worker`)**: Background worker (`:3001` `/health`) consuming `payops:jobs:queue` via `BRPOP` (webhooks with replay, PDFKit invoice generation, billing runs) and `payops:analytics:*` Redis Streams via `XREADGROUP`.
- **`@payops/frontend` (`PayOps/frontend`)**: React 18 + Vite Merchant Control Center served under `/payops/` (with `/checkout/:intentId` Hosted Checkout). Includes tabs for Payments & Simulator, Smart Routing & Chaos, Webhooks & Replay, Invoices & Billing, and RBAC & API Keys.
- **`@payops/mock-psp` (`PayOps/mock-psp`)**: Dual Express mock PSPs (`MockStripe` on `:4001` with `/webhook` sink, `MockPaymob` on `:4002`) with `/admin/chaos` endpoints for latency, failure, and outage injection.

### 2. [`Payops-ecommerce`](Payops-ecommerce) — Microservices E-Commerce Platform

A microservices commerce platform (`payops-microservices`) with strict database-per-service isolation (no cross-database foreign keys) and OpenTelemetry + Prometheus/Grafana/Tempo observability:

- **`services/web`**: Next.js 15 storefront (`/`, `/products`, `/cart`, `/account`, `/orders`, `/track`, `/checkout/success`, `/checkout/cancel`, `/admin/*`) and allowlisted BFF proxy forwarding to `commerce` and `identity`, plus `/api/invoice` for streaming PayOps PDF invoices.
- **`services/commerce`**: Next.js 15 API + Prisma financial backend (`commerce-db`). Owns catalog, orders, coupons, double-entry ledger, outbox events, PayOps/Stripe webhook settlement, and `/api/internal/maintenance`.
- **`services/identity`**: Node.js HTTP + Prisma service (`identity-db`, `:3200`) owning customer accounts (`scrypt` password hashing), sessions, and carts.
- **`services/gateway`**: Built-in standalone PayOps-compatible gateway (`:3010` on host, PGlite/Postgres) used when running `Payops-ecommerce` standalone without the external `PayOps` stack.
- **`worker`**: Maintenance container calling `commerce`'s `/api/internal/maintenance` endpoint every minute to reconcile/cancel abandoned checkouts.

### 3. [`payops-gitops`](payops-gitops) — Kubernetes GitOps & Cluster Operations

Manages the Kubernetes desired state for `PayOps`, `Payops-ecommerce`, and cluster add-ons using Argo CD's App-of-Apps pattern (`prune: true`, `selfHeal: true`):

- **Environments**:
  - `kind-dev` (`apps/bootstrap/root-app-kind.yaml` → `apps/clusters/kind-dev`): Local Kind cluster routing `payops.localhost` and `shop.localhost` through `ingress-nginx` (`ClusterIP`). Secrets are encrypted with `ansible-vault` (`ops/ansible/vars/local-dev-secrets.yml`).
  - `eks-prod` (`apps/bootstrap/root-app.yaml` → `apps/clusters/eks-prod`): Production EKS cluster (`payops-prod-eks` in `eu-north-1`) with AWS NLB `ingress-nginx`, AWS ECR images, External Secrets Operator (`SecretStore` + `ExternalSecret` via IRSA from AWS Secrets Manager), and `kube-prometheus-stack` (Prometheus, Grafana, Alertmanager).
- **Sync Waves**: `0` (`ingress-nginx`) → `1` (`payops` in `payops-control`) → `2` (`ecommerce` in `ecommerce`) → `3` (`monitoring` in `monitoring`, prod only).
- **Automation (`ops/ansible/`)**: `prepare-kind-dev.yml` and `prepare-eks.yml` playbooks for one-command cluster bootstrapping.

---

## Getting Started

### 1. Clone with Submodules

```bash
git clone --recurse-submodules https://github.com/<your-org>/PayOps-Platform.git
cd PayOps-Platform

# Or, if already cloned without --recurse-submodules:
git submodule update --init --recursive
```

### 2. Local Development (Docker Compose)

#### Run `PayOps` Control Plane

```bash
cd PayOps
cp .env.example .env
docker compose up --build -d
```

> **Note**: `PayOps/docker-compose.yml` attaches `worker` to an external network (`PAYOPS_ECOMMERCE_NETWORK`, defaulting to `payops-v2_backend`). Create that network first or start `Payops-ecommerce` alongside it.

For local Node development without full containerization:

```bash
cd PayOps
yarn install
yarn migrate
yarn seed
yarn start:mock-psp
yarn dev:backend
yarn dev:worker
yarn start:frontend
```

#### Run `Payops-ecommerce`

```bash
cd Payops-ecommerce
node setup-local.mjs        # Generates .env (or use setup-local.ps1 on Windows)
docker compose up --build -d --wait
```

Default local Compose endpoints:
- **Storefront (`web`)**: `http://localhost:3004`
- **Built-in Gateway (`gateway`)**: `http://localhost:3010`
- **PayOps Control Center (`PayOps` Compose)**: `http://localhost:8083/payops/`
- **Prometheus / Grafana**: `http://localhost:9090` / `http://localhost:3003`

To point `Payops-ecommerce` at the external `PayOps` stack instead of the bundled `gateway`, configure `GATEWAY_URL`, `GATEWAY_PUBLIC_URL`, `GATEWAY_API_KEY`, `GATEWAY_WEBHOOK_SECRET`, `PAYOPS_URL`, and `PAYOPS_API_KEY` in `Payops-ecommerce/.env`.

### 3. Local Kubernetes (`kind-dev` via GitOps)

```bash
cd payops-gitops
kind create cluster --name payops-dev
node ops/ansible/import-local-env.mjs
ansible-vault encrypt ops/ansible/vars/local-dev-secrets.yml
ansible-playbook ops/ansible/prepare-kind-dev.yml --ask-vault-pass \
  -e kind_cluster_name='payops-dev' \
  -e argocd_chart_version='<argocd-chart-version>'

# Expose ingress-nginx locally on :8080 (payops.localhost & shop.localhost)
kubectl --context kind-payops-dev -n ingress-nginx port-forward service/ingress-nginx-controller 8080:80
```

### 4. Production Kubernetes (`eks-prod` via GitOps)

Requires a provisioned EKS cluster (`payops-prod-eks`), ECR images, and AWS Secrets Manager secrets (`payops/prod/control-secrets` and `ecommerce/prod/app-secrets`) with an ESO IRSA role:

```bash
cd payops-gitops
ansible-playbook ops/ansible/prepare-eks.yml \
  -e eks_context='<eks-kubectl-context>' \
  -e aws_region='eu-north-1' \
  -e eso_irsa_role_arn='<eso-irsa-role-arn>' \
  -e argocd_chart_version='<argocd-chart-version>' \
  -e external_secrets_chart_version='<eso-chart-version>'
```

---

## Testing & Verification

| Scope | Commands |
| :--- | :--- |
| **`PayOps` Unit & Integration** | `cd PayOps && yarn test:unit && yarn test:integration` |
| **`Payops-ecommerce` Smoke** | `cd Payops-ecommerce && npm run test:smoke` |
| **`Payops-ecommerce` Gateway** | `cd Payops-ecommerce/services/gateway && npm test` |
| **`payops-gitops` Kustomize Render** | `cd payops-gitops && kubectl kustomize apps/payops/overlays/prod && kubectl kustomize apps/ecommerce/overlays/prod && kubectl kustomize apps/clusters/eks-prod` |
| **`payops-gitops` Prod Readiness** | `cd payops-gitops && bash apps/ecommerce/scripts/verify-prod-ready.sh` |

---

## Documentation Index

- **PayOps**: [`PayOps/README.md`](PayOps/README.md) · [`PayOps/PAYOPS_ARCHITECTURE.md`](PayOps/PAYOPS_ARCHITECTURE.md) · [`PayOps/payops-contract.md`](PayOps/payops-contract.md)
- **Payops-ecommerce**: [`Payops-ecommerce/README.md`](Payops-ecommerce/README.md) · [`Payops-ecommerce/docs/ARCHITECTURE.md`](Payops-ecommerce/docs/ARCHITECTURE.md) · [`Payops-ecommerce/docs/API.md`](Payops-ecommerce/docs/API.md) · [`Payops-ecommerce/docs/GATEWAY.md`](Payops-ecommerce/docs/GATEWAY.md) · [`Payops-ecommerce/docs/OPERATIONS.md`](Payops-ecommerce/docs/OPERATIONS.md)
- **payops-gitops**: [`payops-gitops/README.md`](payops-gitops/README.md) · [`payops-gitops/ops/ansible/README.md`](payops-gitops/ops/ansible/README.md)
