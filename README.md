# PayOps Platform

An end-to-end **B2B2C** payment orchestration, e-commerce, and cloud-native Kubernetes GitOps platform.

This umbrella repository consolidates the three application/GitOps submodules alongside the AWS Terraform infrastructure:

| Component | Upstream / Path | Purpose | Core Stack |
| :--- | :--- | :--- | :--- |
| **[`PayOps`](PayOps)** | [`MohamedTantawey/PayOps`](https://github.com/MohamedTantawey/PayOps.git) | B2B Payment Orchestration & Control Plane (multi-PSP routing, PCI vault, billing, PDF invoicing, webhooks, hosted checkout) | Node.js 20+, Express 4, React 18 + Vite, PostgreSQL 16, Redis 7 |
| **[`Payops-ecommerce`](Payops-ecommerce)** | [`abdalrhman-mostafa/Payops-ecommerce`](https://github.com/abdalrhman-mostafa/Payops-ecommerce.git) | B2C Microservices E-Commerce Storefront & Financial Backend (storefront, BFF, double-entry ledger, identity, worker) | Next.js 15, TypeScript, Prisma, PostgreSQL 16, OpenTelemetry |
| **[`payops-gitops`](payops-gitops)** | [`abdalrhman-mostafa/payops-gitops`](https://github.com/abdalrhman-mostafa/payops-gitops.git) | Kubernetes GitOps CD & Cluster Operations (Argo CD App-of-Apps, Kustomize overlays, Helm add-ons, Ansible bootstraps) | Kubernetes, Argo CD, Kustomize, Helm, External Secrets Operator, Ansible |
| **[`terraform`](terraform)** | [`terraform/`](terraform) | Modular AWS IaC for EKS, VPC, IAM/IRSA, ECR, Ingress, Argo CD, and optional S3 invoice storage | Terraform, AWS (EKS, VPC, ECR, EBS CSI, S3, IAM), Helm |

## Business Idea (B2B2C)

PayOps Platform models a complete **Business-to-Business-to-Consumer (B2B2C)** commerce and payments ecosystem:

- **B2B — Payment Orchestration & Control Plane ([`PayOps`](PayOps))**: Acts as a multi-tenant payment infrastructure provider for merchants. Merchants integrate via API keys (`sk_test_` / `sk_live_`) to accept payments through a hosted checkout, vault cards securely (AES-256-GCM), configure smart multi-PSP routing (`MockStripe`, `MockPaymob`) with automatic failover, manage RBAC & webhooks, and generate PDF invoices and merchant billing runs.
- **B2C — E-Commerce Storefront ([`Payops-ecommerce`](Payops-ecommerce))**: Acts as the consumer-facing merchant storefront where end customers browse products, manage carts, place orders, and download invoices. Instead of coupling directly to individual payment processors, the storefront delegates payment collection and invoicing to the PayOps B2B gateway and settles orders asynchronously via signed webhooks into a double-entry financial ledger.

---

## System Design & Backend API Workflow

```mermaid
flowchart LR
    User(["Customer / Merchant Browser"]) -->|"/ , /products, /cart, /admin"| Ing["ingress-nginx"]
    User -->|"/payops , /checkout/:intentId"| Ing

    subgraph ECOM["Payops-ecommerce · namespace ecommerce"]
        Web["web<br/>Next.js Storefront & BFF · :3000"]
        Identity["identity<br/>Auth, Session, Cart · :3200"]
        Commerce["commerce<br/>Orders, Ledger, Outbox · :3000"]
        EcomWorker["worker<br/>Maintenance Cron"]
        CommerceDB[("commerce-db<br/>Postgres 16")]
        IdentityDB[("identity-db<br/>Postgres 16")]

        Web -->|"x-service-token"| Identity
        Web -->|"x-service-token"| Commerce
        Identity --> IdentityDB
        Commerce --> CommerceDB
        EcomWorker -->|"/api/internal/maintenance"| Commerce
    end

    subgraph CTRL["PayOps Control Plane · namespace payops-control"]
        PayOpsFE["frontend<br/>Control Center & Hosted Checkout · :80"]
        PayOpsBE["backend<br/>API Gateway & Routing Engine · :3000"]
        PayOpsWorker["worker<br/>BRPOP & Streams · :3001"]
        MockPSP["mock-psp<br/>MockStripe :4001 / MockPaymob :4002"]
        PayOpsDB[("postgres<br/>Postgres 16")]
        Redis[("redis<br/>Redis 7")]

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
    PayOpsWorker -->|"Signed Webhook<br/>X-PayOps-Signature"| Commerce

    classDef client fill:#16222E,stroke:#16222E,color:#FFFFFF
    classDef entry fill:#2F6DA8,stroke:#2F6DA8,color:#FFFFFF
    classDef svc fill:#EAF2FA,stroke:#2F6DA8,color:#16222E
    classDef store fill:#E4F2EF,stroke:#1F7A6F,color:#16222E
    classDef external fill:#F1EBFA,stroke:#6B4E9B,color:#16222E

    class User client
    class Ing entry
    class Web,Identity,Commerce,EcomWorker,PayOpsFE,PayOpsBE,PayOpsWorker svc
    class CommerceDB,IdentityDB,PayOpsDB,Redis store
    class MockPSP external
```
```

### Backend APIs

- **PayOps B2B Control Plane (`PayOps/backend`)**:
  - `/api/payments` — Payment intent lifecycle (create, confirm, capture, refund) with `SELECT ... FOR UPDATE` state locking, `Idempotency-Key` enforcement, and `x-payops-mode` (`test`/`live`) isolation.
  - `/api/routing` — Smart routing rule & algorithm management (`single`, `priority`, `volume_split`, `rule`) with Gateway Status Mapping (GSM) failover across PSP connectors.
  - `/api/webhooks` — Merchant webhook registration, HMAC-SHA256 signing, and manual/automatic delivery replay.
  - `/api/invoices` & `/api/billing` — PDFKit invoice generation/retrieval and merchant billing runs.
  - `/api/admin` & `/status` — RBAC, API key issuance, Swagger UI (`/api-docs`), and Prometheus `/metrics`.
- **Payops-ecommerce B2C Services (`Payops-ecommerce/services`)**:
  - `identity` (`:3200`) — Customer registration/login (`scrypt`), session management, and persistent shopping carts (`identity-db`).
  - `commerce` (`/api/*`) — Product catalog (`/api/catalog`), checkout orchestration (`/api/checkout`, `/api/marketplace/checkout`), refunds (`/api/refunds`), webhook settlement (`/api/webhooks/payops`, `/api/webhooks/stripe`), double-entry `LedgerEntry` accounting, outbox events, and `/api/internal/maintenance` (`commerce-db`).
  - `web` (Next.js 15) — Storefront UI and allowlisted BFF proxy forwarding `x-service-token` to `identity` and `commerce`, plus `/api/invoice` for streaming PayOps PDF invoices.

### End-to-End Checkout & Settlement Flow

1. **Checkout Initiation**: A customer checks out in `Payops-ecommerce` (`web` → `commerce`). `commerce` calls `POST ${GATEWAY_URL}/api/payments` (`confirm: false`, `Idempotency-Key`, `return_url`, `cancel_url`) and redirects the browser to `${GATEWAY_PUBLIC_URL}${intent.pay_path}`.
2. **Hosted Checkout & Smart Routing**: `PayOps` (`frontend` → `backend`) tokenizes the card in its AES-256-GCM PCI vault (`vault_tokens`) and runs the active routing algorithm across configured connectors (`MockStripe`, `MockPaymob`). GSM aborts on hard declines and fails over on soft declines or 5xx/timeouts.
3. **Async Webhooks & Invoicing**: `PayOps` `backend` pushes jobs onto Redis (`payops:jobs:queue`) and analytics events onto Redis Streams (`payops:analytics:test` / `payops:analytics:live`). `PayOps` `worker` pops jobs via `BRPOP` to generate PDF invoices (PDFKit) and deliver HMAC-SHA256-signed webhooks (`X-PayOps-Signature`, `X-PayOps-Timestamp`).
4. **Order Settlement & Invoice Download**: `commerce` verifies the webhook signature at `POST /api/webhooks/payops`, marks the order settled, posts double-entry `LedgerEntry` rows, and emits cart-cleanup outbox events. Customers can then download their PDF invoice from `/checkout/success` via `web`'s `/api/invoice` proxy.

---

## CI/CD Workflow (Jenkins + SonarQube + Argo CD GitOps)

```mermaid
flowchart LR
    Git["Git Push<br/>PayOps / Payops-ecommerce"]

    subgraph CI["Continuous Integration · Jenkins"]
        Jenkins["Jenkins CI"]
        Unit["Unit Tests &<br/>Compose Config Validation"]
        Sonar["SonarQube Analysis<br/>& Quality Gate"]
        Build["Docker Compose Build<br/>8 Images"]
        E2E["Isolated Compose Stack<br/>+ Integration & Smoke Tests"]
        PushImg["Push Tagged Images<br/>Docker Hub & Amazon ECR"]
        Jenkins --> Unit --> Sonar --> Build --> E2E --> PushImg
    end

    subgraph CD["Continuous Delivery · Argo CD"]
        GitOps["payops-gitops<br/>Kustomize Overlays"]
        Argo["Argo CD<br/>App-of-Apps, selfHeal & prune"]
        K8s["Kind (dev) / Amazon EKS (prod)"]
        GitOps --> Argo --> K8s
    end

    Git --> Jenkins
    PushImg --> GitOps

    classDef trigger fill:#16222E,stroke:#16222E,color:#FFFFFF
    classDef ci fill:#EAF2FA,stroke:#2F6DA8,color:#16222E
    classDef cd fill:#E4F2EF,stroke:#1F7A6F,color:#16222E
    classDef target fill:#FDF1E3,stroke:#B4762A,color:#16222E

    class Git trigger
    class Jenkins,Unit,Sonar,Build,E2E,PushImg ci
    class GitOps,Argo cd
    class K8s target
```
```

1. **Continuous Integration (`PayOps/Jenkinsfile` & `Payops-ecommerce/Jenkinsfile`)**:
   - Validates `docker-compose.yml` and runs unit tests (`yarn test:unit` / `npm test`).
   - Runs **SonarQube** static analysis (`sonar-scanner`) and blocks on `waitForQualityGate`.
   - Builds all service images, boots an isolated Docker Compose stack, runs integration tests (`yarn test:integration` / `compose-smoke.mjs`) and HTTP health smoke checks, then pushes tagged images (`:${BUILD_NUMBER}` and `:latest`) to Docker Hub and (when `DEPLOY_TO_AWS = true`) Amazon ECR (`eu-north-1`).
2. **Continuous Delivery (`payops-gitops` + Argo CD)**:
   - Argo CD reconciles cluster state using the App-of-Apps pattern (`prune: true`, `selfHeal: true`) in ordered sync waves:
     - **Wave `0`**: `ingress-nginx`
     - **Wave `1`**: `payops` (`payops-control` namespace)
     - **Wave `2`**: `ecommerce` (`ecommerce` namespace)
     - **Wave `3`**: `monitoring` (`kube-prometheus-stack` in `monitoring`, prod only)
   - Production secrets are synced from AWS Secrets Manager via External Secrets Operator (IRSA).

---

## AWS Deployment Architecture (Terraform)

The [`terraform/`](terraform) stack provisions the production/dev AWS infrastructure in `eu-north-1`:

![PayOps AWS architecture](terraform/docs/aws-architecture.jpg)

*One VPC with two public subnets and no NAT gateway, the EKS cluster and its add-ons, the two application namespaces, and the app entry through ingress-nginx over HTTP on port 80.*
```

- **Networking ([`modules/vpc`](terraform/modules/vpc/main.tf))**: Dedicated VPC (`10.0.0.0/16` in `prod`, `10.1.0.0/16` in `dev`), Internet Gateway, and 2 public subnets across `eu-north-1a` and `eu-north-1b` (cost-optimized without NAT Gateways), tagged with `kubernetes.io/role/elb = 1`.
- **IAM & Security ([`modules/security`](terraform/modules/security/main.tf))**: Dedicated IAM roles for the EKS control plane (`AmazonEKSClusterPolicy`) and worker nodes (`AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly`), plus an EKS OIDC provider for IRSA.
- **Container Registry ([`modules/ecr`](terraform/modules/ecr/main.tf))**: 8 dedicated ECR repositories (`payops-backend`, `payops-worker`, `payops-frontend`, `payops-mock-psp`, `ecommerce-commerce`, `ecommerce-identity`, `ecommerce-web`, `ecommerce-worker`) with AES-256 encryption, scan-on-push, and a lifecycle policy keeping the 15 most recent images.
- **EKS Cluster & Add-ons ([`modules/eks`](terraform/modules/eks/main.tf))**:
  - EKS `1.36` with CloudWatch control-plane logs (`api`, `audit`, `authenticator`; 14-day retention in prod, 7-day in dev).
  - Managed Node Group: `m7i-flex.large` `ON_DEMAND` (prod: 2–4 nodes) or `t3.medium` `SPOT` (dev: 2–4 nodes, desired 3).
  - Core add-ons (`vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver` with IRSA) plus automatic demotion of `gp2` in favor of an encrypted **`gp3` default StorageClass** (`WaitForFirstConsumer`) for all 4 stateful PVCs (`postgres`, `commerce-db`, `identity-db`, `invoice-storage`).
  - Helm deployments for **`ingress-nginx`** (internet-facing AWS LoadBalancer with `strict-validate-path-type = false` and `use-forwarded-headers = true` for B2C regex paths like `/(?!api...)`) and **`argo-cd`**.
- **Optional S3 Invoice Storage ([`modules/storage`](terraform/modules/storage/main.tf))**: Controlled by `enable_s3_invoices` (defaults to `false` while invoices use the EBS PVC). When enabled, provisions a private, versioned, AES-256 S3 bucket and an IRSA role bound to `payops-control:payops-invoices-sa`.

Deploy AWS infrastructure with Terraform:

```bash
cd terraform
cp prod.tfvars.example prod.tfvars
terraform init
terraform workspace select prod || terraform workspace new prod
terraform plan -var-file=prod.tfvars
terraform apply -var-file=prod.tfvars
```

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

An end-to-end **B2B2C** payment orchestration, e-commerce, and cloud-native Kubernetes GitOps platform.

This umbrella repository consolidates the three application/GitOps submodules alongside the AWS Terraform infrastructure:

| Component | Upstream / Path | Purpose | Core Stack |
| :--- | :--- | :--- | :--- |
| **[`PayOps`](PayOps)** | [`MohamedTantawey/PayOps`](https://github.com/MohamedTantawey/PayOps.git) | B2B Payment Orchestration & Control Plane (multi-PSP routing, PCI vault, billing, PDF invoicing, webhooks, hosted checkout) | Node.js 20+, Express 4, React 18 + Vite, PostgreSQL 16, Redis 7 |
| **[`Payops-ecommerce`](Payops-ecommerce)** | [`abdalrhman-mostafa/Payops-ecommerce`](https://github.com/abdalrhman-mostafa/Payops-ecommerce.git) | B2C Microservices E-Commerce Storefront & Financial Backend (storefront, BFF, double-entry ledger, identity, worker) | Next.js 15, TypeScript, Prisma, PostgreSQL 16, OpenTelemetry |
| **[`payops-gitops`](payops-gitops)** | [`abdalrhman-mostafa/payops-gitops`](https://github.com/abdalrhman-mostafa/payops-gitops.git) | Kubernetes GitOps CD & Cluster Operations (Argo CD App-of-Apps, Kustomize overlays, Helm add-ons, Ansible bootstraps) | Kubernetes, Argo CD, Kustomize, Helm, External Secrets Operator, Ansible |
| **[`terraform`](terraform)** | [`terraform/`](terraform) | Modular AWS IaC for EKS, VPC, IAM/IRSA, ECR, Ingress, Argo CD, and optional S3 invoice storage | Terraform, AWS (EKS, VPC, ECR, EBS CSI, S3, IAM), Helm |

## Business Idea (B2B2C)

PayOps Platform models a complete **Business-to-Business-to-Consumer (B2B2C)** commerce and payments ecosystem:

- **B2B — Payment Orchestration & Control Plane ([`PayOps`](PayOps))**: Acts as a multi-tenant payment infrastructure provider for merchants. Merchants integrate via API keys (`sk_test_` / `sk_live_`) to accept payments through a hosted checkout, vault cards securely (AES-256-GCM), configure smart multi-PSP routing (`MockStripe`, `MockPaymob`) with automatic failover, manage RBAC & webhooks, and generate PDF invoices and merchant billing runs.
- **B2C — E-Commerce Storefront ([`Payops-ecommerce`](Payops-ecommerce))**: Acts as the consumer-facing merchant storefront where end customers browse products, manage carts, place orders, and download invoices. Instead of coupling directly to individual payment processors, the storefront delegates payment collection and invoicing to the PayOps B2B gateway and settles orders asynchronously via signed webhooks into a double-entry financial ledger.

---

## System Design & Backend API Workflow

```mermaid
flowchart LR
    User(["Customer / Merchant Browser"]) -->|"/ , /products, /cart, /admin"| Ing["ingress-nginx"]
    User -->|"/payops , /checkout/:intentId"| Ing

    subgraph ECOM["Payops-ecommerce · namespace ecommerce"]
        Web["web<br/>Next.js Storefront & BFF · :3000"]
        Identity["identity<br/>Auth, Session, Cart · :3200"]
        Commerce["commerce<br/>Orders, Ledger, Outbox · :3000"]
        EcomWorker["worker<br/>Maintenance Cron"]
        CommerceDB[("commerce-db<br/>Postgres 16")]
        IdentityDB[("identity-db<br/>Postgres 16")]

        Web -->|"x-service-token"| Identity
        Web -->|"x-service-token"| Commerce
        Identity --> IdentityDB
        Commerce --> CommerceDB
        EcomWorker -->|"/api/internal/maintenance"| Commerce
    end

    subgraph CTRL["PayOps Control Plane · namespace payops-control"]
        PayOpsFE["frontend<br/>Control Center & Hosted Checkout · :80"]
        PayOpsBE["backend<br/>API Gateway & Routing Engine · :3000"]
        PayOpsWorker["worker<br/>BRPOP & Streams · :3001"]
        MockPSP["mock-psp<br/>MockStripe :4001 / MockPaymob :4002"]
        PayOpsDB[("postgres<br/>Postgres 16")]
        Redis[("redis<br/>Redis 7")]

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
    PayOpsWorker -->|"Signed Webhook<br/>X-PayOps-Signature"| Commerce

    classDef client fill:#16222E,stroke:#16222E,color:#FFFFFF
    classDef entry fill:#2F6DA8,stroke:#2F6DA8,color:#FFFFFF
    classDef svc fill:#EAF2FA,stroke:#2F6DA8,color:#16222E
    classDef store fill:#E4F2EF,stroke:#1F7A6F,color:#16222E
    classDef external fill:#F1EBFA,stroke:#6B4E9B,color:#16222E

    class User client
    class Ing entry
    class Web,Identity,Commerce,EcomWorker,PayOpsFE,PayOpsBE,PayOpsWorker svc
    class CommerceDB,IdentityDB,PayOpsDB,Redis store
    class MockPSP external
```

### Backend APIs

- **PayOps B2B Control Plane (`PayOps/backend`)**:
  - `/api/payments` — Payment intent lifecycle (create, confirm, capture, refund) with `SELECT ... FOR UPDATE` state locking, `Idempotency-Key` enforcement, and `x-payops-mode` (`test`/`live`) isolation.
  - `/api/routing` — Smart routing rule & algorithm management (`single`, `priority`, `volume_split`, `rule`) with Gateway Status Mapping (GSM) failover across PSP connectors.
  - `/api/webhooks` — Merchant webhook registration, HMAC-SHA256 signing, and manual/automatic delivery replay.
  - `/api/invoices` & `/api/billing` — PDFKit invoice generation/retrieval and merchant billing runs.
  - `/api/admin` & `/status` — RBAC, API key issuance, Swagger UI (`/api-docs`), and Prometheus `/metrics`.
- **Payops-ecommerce B2C Services (`Payops-ecommerce/services`)**:
  - `identity` (`:3200`) — Customer registration/login (`scrypt`), session management, and persistent shopping carts (`identity-db`).
  - `commerce` (`/api/*`) — Product catalog (`/api/catalog`), checkout orchestration (`/api/checkout`, `/api/marketplace/checkout`), refunds (`/api/refunds`), webhook settlement (`/api/webhooks/payops`, `/api/webhooks/stripe`), double-entry `LedgerEntry` accounting, outbox events, and `/api/internal/maintenance` (`commerce-db`).
  - `web` (Next.js 15) — Storefront UI and allowlisted BFF proxy forwarding `x-service-token` to `identity` and `commerce`, plus `/api/invoice` for streaming PayOps PDF invoices.

### End-to-End Checkout & Settlement Flow

1. **Checkout Initiation**: A customer checks out in `Payops-ecommerce` (`web` → `commerce`). `commerce` calls `POST ${GATEWAY_URL}/api/payments` (`confirm: false`, `Idempotency-Key`, `return_url`, `cancel_url`) and redirects the browser to `${GATEWAY_PUBLIC_URL}${intent.pay_path}`.
2. **Hosted Checkout & Smart Routing**: `PayOps` (`frontend` → `backend`) tokenizes the card in its AES-256-GCM PCI vault (`vault_tokens`) and runs the active routing algorithm across configured connectors (`MockStripe`, `MockPaymob`). GSM aborts on hard declines and fails over on soft declines or 5xx/timeouts.
3. **Async Webhooks & Invoicing**: `PayOps` `backend` pushes jobs onto Redis (`payops:jobs:queue`) and analytics events onto Redis Streams (`payops:analytics:test` / `payops:analytics:live`). `PayOps` `worker` pops jobs via `BRPOP` to generate PDF invoices (PDFKit) and deliver HMAC-SHA256-signed webhooks (`X-PayOps-Signature`, `X-PayOps-Timestamp`).
4. **Order Settlement & Invoice Download**: `commerce` verifies the webhook signature at `POST /api/webhooks/payops`, marks the order settled, posts double-entry `LedgerEntry` rows, and emits cart-cleanup outbox events. Customers can then download their PDF invoice from `/checkout/success` via `web`'s `/api/invoice` proxy.

---

## CI/CD Workflow (Jenkins + SonarQube + Argo CD GitOps)

```mermaid
flowchart LR
    Git["Git Push<br/>PayOps / Payops-ecommerce"]

    subgraph CI["Continuous Integration · Jenkins"]
        Jenkins["Jenkins CI"]
        Unit["Unit Tests &<br/>Compose Config Validation"]
        Sonar["SonarQube Analysis<br/>& Quality Gate"]
        Build["Docker Compose Build<br/>8 Images"]
        E2E["Isolated Compose Stack<br/>+ Integration & Smoke Tests"]
        PushImg["Push Tagged Images<br/>Docker Hub & Amazon ECR"]
        Jenkins --> Unit --> Sonar --> Build --> E2E --> PushImg
    end

    subgraph CD["Continuous Delivery · Argo CD"]
        GitOps["payops-gitops<br/>Kustomize Overlays"]
        Argo["Argo CD<br/>App-of-Apps, selfHeal & prune"]
        K8s["Kind (dev) / Amazon EKS (prod)"]
        GitOps --> Argo --> K8s
    end

    Git --> Jenkins
    PushImg --> GitOps

    classDef trigger fill:#16222E,stroke:#16222E,color:#FFFFFF
    classDef ci fill:#EAF2FA,stroke:#2F6DA8,color:#16222E
    classDef cd fill:#E4F2EF,stroke:#1F7A6F,color:#16222E
    classDef target fill:#FDF1E3,stroke:#B4762A,color:#16222E

    class Git trigger
    class Jenkins,Unit,Sonar,Build,E2E,PushImg ci
    class GitOps,Argo cd
    class K8s target
```

1. **Continuous Integration (`PayOps/Jenkinsfile` & `Payops-ecommerce/Jenkinsfile`)**:
   - Validates `docker-compose.yml` and runs unit tests (`yarn test:unit` / `npm test`).
   - Runs **SonarQube** static analysis (`sonar-scanner`) and blocks on `waitForQualityGate`.
   - Builds all service images, boots an isolated Docker Compose stack, runs integration tests (`yarn test:integration` / `compose-smoke.mjs`) and HTTP health smoke checks, then pushes tagged images (`:${BUILD_NUMBER}` and `:latest`) to Docker Hub and (when `DEPLOY_TO_AWS = true`) Amazon ECR (`eu-north-1`).
2. **Continuous Delivery (`payops-gitops` + Argo CD)**:
   - Argo CD reconciles cluster state using the App-of-Apps pattern (`prune: true`, `selfHeal: true`) in ordered sync waves:
     - **Wave `0`**: `ingress-nginx`
     - **Wave `1`**: `payops` (`payops-control` namespace)
     - **Wave `2`**: `ecommerce` (`ecommerce` namespace)
     - **Wave `3`**: `monitoring` (`kube-prometheus-stack` in `monitoring`, prod only)
   - Production secrets are synced from AWS Secrets Manager via External Secrets Operator (IRSA).

---

## AWS Deployment Architecture (Terraform)

The [`terraform/`](terraform) stack provisions the production/dev AWS infrastructure in `eu-north-1`:

![PayOps AWS architecture](terraform/docs/aws-architecture.jpg)

*One VPC with two public subnets and no NAT gateway, the EKS cluster and its add-ons, the two application namespaces, and the app entry through ingress-nginx over HTTP on port 80.*

- **Networking ([`modules/vpc`](terraform/modules/vpc/main.tf))**: Dedicated VPC (`10.0.0.0/16` in `prod`, `10.1.0.0/16` in `dev`), Internet Gateway, and 2 public subnets across `eu-north-1a` and `eu-north-1b` (cost-optimized without NAT Gateways), tagged with `kubernetes.io/role/elb = 1`.
- **IAM & Security ([`modules/security`](terraform/modules/security/main.tf))**: Dedicated IAM roles for the EKS control plane (`AmazonEKSClusterPolicy`) and worker nodes (`AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly`), plus an EKS OIDC provider for IRSA.
- **Container Registry ([`modules/ecr`](terraform/modules/ecr/main.tf))**: 8 dedicated ECR repositories (`payops-backend`, `payops-worker`, `payops-frontend`, `payops-mock-psp`, `ecommerce-commerce`, `ecommerce-identity`, `ecommerce-web`, `ecommerce-worker`) with AES-256 encryption, scan-on-push, and a lifecycle policy keeping the 15 most recent images.
- **EKS Cluster & Add-ons ([`modules/eks`](terraform/modules/eks/main.tf))**:
  - EKS `1.36` with CloudWatch control-plane logs (`api`, `audit`, `authenticator`; 14-day retention in prod, 7-day in dev).
  - Managed Node Group: `m7i-flex.large` `ON_DEMAND` (prod: 2–4 nodes) or `t3.medium` `SPOT` (dev: 2–4 nodes, desired 3).
  - Core add-ons (`vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver` with IRSA) plus automatic demotion of `gp2` in favor of an encrypted **`gp3` default StorageClass** (`WaitForFirstConsumer`) for all 4 stateful PVCs (`postgres`, `commerce-db`, `identity-db`, `invoice-storage`).
  - Helm deployments for **`ingress-nginx`** (internet-facing AWS LoadBalancer with `strict-validate-path-type = false` and `use-forwarded-headers = true` for B2C regex paths like `/(?!api...)`) and **`argo-cd`**.
- **Optional S3 Invoice Storage ([`modules/storage`](terraform/modules/storage/main.tf))**: Controlled by `enable_s3_invoices` (defaults to `false` while invoices use the EBS PVC). When enabled, provisions a private, versioned, AES-256 S3 bucket and an IRSA role bound to `payops-control:payops-invoices-sa`.

Deploy AWS infrastructure with Terraform:

```bash
cd terraform
cp prod.tfvars.example prod.tfvars
terraform init
terraform workspace select prod || terraform workspace new prod
terraform plan -var-file=prod.tfvars
terraform apply -var-file=prod.tfvars
```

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
- **terraform**: [`terraform/README.md`](terraform/README.md)
