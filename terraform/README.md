# PayOps: Cloud & Infrastructure as Code

**Eyad Abouzaid** · Cloud & IaC lane · `terraform/` in the PayOps umbrella repo

`eu-north-1` · Amazon EKS 1.36 · Terraform ≥ 1.6 · 5 modules (4 enabled by default) · 47 resource and data blocks inside modules · 27 root inputs

![PayOps AWS architecture](docs/aws-architecture.jpg)

*The architecture: one VPC with two public subnets, the EKS cluster and its add-ons, the two namespaces, and the app entry through ingress-nginx over HTTP on port 80.*

![Terraform file tree](docs/terraform-tree.jpg)

*The layout: four `.tf` files at the root and five modules.*

The same content as a downloadable [PDF](docs/cloud-iac-notes.pdf).

## 1. Scope

PayOps is a payments platform built by a team of five. This document covers one lane of it: the AWS infrastructure, written in Terraform, plus the two in-cluster releases Terraform seeds so that the GitOps loop can start. Container images, Kubernetes manifests, the CI pipeline and monitoring belong to the other lanes and appear here only where this stack hands them something.

| Phase | Owned by | What it covers | Where it lives |
| :--- | :--- | :--- | :--- |
| Day 0 cloud | Terraform | VPC, IAM roles, ECR, the EKS cluster and its add-ons, the default `gp3` StorageClass, and two Helm releases (`ingress-nginx`, Argo CD) that make the cluster reachable and give GitOps a controller. | `terraform/` |
| Day 1 bootstrap | Ansible, once per cluster | Upgrades Argo CD, installs External Secrets Operator, applies the Argo CD root Application. Never re-runs in steady state. | `payops-gitops/ops/ansible` |
| Day 2 steady state | Argo CD | Reconciles declared workloads from Git. The EKS app definitions set waves for ingress, PayOps, the storefront and monitoring. | `payops-gitops/apps` |

Terraform uses the `kubernetes` and `helm` providers to seed the cluster. The handoff is not fully clean in the checked-in code: GitOps also declares `ingress-nginx`, so two definitions can overlap. See [7. Known gaps and next steps](#7-known-gaps-and-next-steps).

## 2. AWS services and dependencies

| Service | Role in this stack | Provisioned by / notes |
| :--- | :--- | :--- |
| Amazon VPC | One `10.0.0.0/16` network, internet gateway, two public subnets in `eu-north-1a` and `1b`, one public route table. | `modules/vpc`. No NAT gateway and no private subnets; subnets carry `kubernetes.io/role/elb = 1`. |
| Amazon EKS | Managed control plane (`payops-prod-eks`), Kubernetes 1.36, API/audit/authenticator logging. | `modules/eks`. Public and private endpoint both enabled. |
| Amazon EC2 | Managed node group backing the cluster: desired 2, min 2, max 4. Instance type and capacity type are variables. | `modules/eks`. Nodes sit in the two public subnets. |
| EKS add-ons | `vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver`. | Managed add-on resources, not `kubectl`; the CSI driver runs under its own IRSA role. |
| Amazon ECR | Eight repositories, one per service, scan-on-push, AES-256, lifecycle keeping 15 images. | `modules/ecr`, `for_each` over a list variable. |
| AWS IAM | Cluster role, node role, EBS CSI role, External Secrets Operator role, optional invoices role; assume-role policies built with policy documents. | `modules/security`, `modules/eks`, `modules/storage`. |
| IAM OIDC provider + STS | IRSA: pods assume a role through the cluster's OIDC issuer, scoped to a namespace and service account. | Created in `modules/eks` from the cluster issuer and a TLS thumbprint. |
| Amazon EBS (gp3) | Block storage for the four stateful claims: `postgres`, `commerce-db`, `identity-db`, `invoice-storage`. | Volumes are created by the CSI driver when a claim binds; Terraform owns the StorageClass. |
| Elastic Load Balancing | Internet-facing load balancer for `ingress-nginx`. The architecture diagram above shows the app entry over HTTP on port 80. The app Ingress manifests configure no TLS for these routes. | Created at runtime by the `LoadBalancer` service. Terraform sets the service type and internet-facing scheme. |
| Amazon CloudWatch Logs | One log group for control-plane logs, 14-day retention. | `modules/eks`. No agent, no Container Insights. |
| Amazon S3 | Invoice bucket with versioning, AES-256 and public access blocked, plus an IRSA role. | `modules/storage`, `count = 0`: written, not applied. Invoices live on the EBS claim. |

**AWS Secrets Manager:** Terraform creates the operator's IRSA role and a policy limited to the secret prefixes the manifests read (`payops/prod/`, `ecommerce/prod/`, `monitoring/prod/`). Ansible installs External Secrets Operator and annotates its service account with that role ARN. GitOps `SecretStore` and `ExternalSecret` manifests then sync values into Kubernetes Secrets in `payops-control`, `ecommerce` and `monitoring`.

Terraform does not create Secrets Manager values. It also does not provision a NAT gateway, RDS, ACM certificates, Route 53 records, or the AWS Load Balancer Controller.

## 3. Module reference

### `modules/vpc` — network

Creates the VPC with DNS hostnames enabled, an internet gateway, two public subnets, a public route table and its associations. Hands over `public_subnet_ids` to EKS and exposes `vpc_id`.

**Decision.** EKS needs two availability zones, and the `elb` tag marks the subnets for public load balancer discovery. There is no NAT gateway: it bills hourly in every zone before it moves a byte, and on a demo budget that charge bought nothing. The trade-off is explicit: nodes have public IPs, no private-subnet boundary, and the only boundary is the security group EKS attaches to the node group, which this configuration does not touch. Private subnets, a NAT per zone and VPC endpoints are recorded as deferred in the cost section, not as a saving.

### `modules/security` — IAM

Creates a role for the control plane (`AmazonEKSClusterPolicy`) and a separate role for the nodes (`AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly`), with assume-role policies built from `aws_iam_policy_document`.

**Decision.** Separate roles give the control plane and workers different policies: the node role gets read-only ECR access for image pulls. Terraform also defines separate IRSA roles for EBS CSI, the External Secrets Operator and the optional invoice bucket, each scoped to one namespace and service account through the cluster's OIDC provider, so no pod carries static AWS keys.

### `modules/ecr` — registry

Creates eight repositories through `for_each`, with scan-on-push, AES-256 encryption and a lifecycle policy that expires everything past the 15 most recent images. Hands over a map of repository URLs for the CI job.

**Decision.** One repository per service means a build pushes one image without touching the others, and adding a service is one line in a list variable. `force_delete` defaults to `false` so a non-empty repository cannot be deleted without an explicit override or cleanup.

### `modules/storage` — S3 + IRSA, disabled

Creates a private, versioned, AES-256 S3 bucket with public access blocked, an IRSA role and a policy scoped to listing that bucket and reading, writing or deleting its objects, bound to `payops-control:payops-invoices-sa`.

**Decision.** The module is gated on `var.enable_s3_invoices`, which is `false`, so `count = 0` and the default configuration creates no bucket. Invoices render to a persistent volume today, so the bucket would be dead weight. The module exists for the day the backend starts using the S3 SDK: turning it on is one variable, and until then it creates nothing.

### `modules/eks` — cluster, nodes, add-ons, StorageClass, Helm

Creates the CloudWatch log group and the cluster, the managed node group, an OIDC provider with a thumbprint read from `tls_certificate`, the three core add-ons plus the EBS CSI driver with its IRSA role, an IRSA role and scoped Secrets Manager policy for the External Secrets Operator, the demotion of the legacy `gp2` default and an encrypted `gp3` default StorageClass, and two Helm releases: `ingress-nginx` (internet-facing `LoadBalancer`) and `argo-cd` (`ClusterIP`).

**Decisions.**

- **IRSA instead of instance-profile permissions.** The EBS CSI role trusts only `kube-system:ebs-csi-controller-sa`. For this AWS access, the CSI controller uses credentials from IRSA instead of node-role permissions or static AWS keys.
- **`gp3` as the cluster default.** The four app claims omit `storageClassName` and inherit the cluster default. Other claims, including monitoring storage, are outside this count. Terraform demotes `gp2` and creates a `gp3` class with `WaitForFirstConsumer`, which delays provisioning until Kubernetes can pick a zone for the first consuming pod.
- **Add-ons as resources, not runbook steps.** Core networking and the storage driver are part of the same Terraform configuration. The application bootstrap is a separate step.
- **`ingress-nginx` with `strict-validate-path-type = false` and forwarded headers.** The storefront ingress uses `ImplementationSpecific` paths with negative lookaheads, which the NGINX admission webhook can reject under strict path validation. The architecture diagram's *longest-prefix match* caption is a simplification: the manifests mix `Prefix` rules and regex, so longest-prefix alone does not describe all routing.
- **Two Helm releases in Terraform.** Terraform seeds `ingress-nginx` and Argo CD. Ansible later upgrades Argo CD and starts GitOps; the EKS app set separately declares `ingress-nginx`. Pick one owner for ingress before relying on both definitions together.
- **Control-plane logs only.** Metrics come from Prometheus, and log ingestion is billed per gigabyte.

Exposes the cluster endpoint and CA, OIDC provider ARN and URL, EBS CSI role ARN and default StorageClass name. Terraform uses the endpoint and CA for its own Kubernetes and Helm providers.

## 4. Cost optimization

Network, compute and storage decisions for the PayOps demo. Each one removes or limits a cost, with something given up in return.

| Decision | What it saves or avoids | Trade-off |
| :--- | :--- | :--- |
| Public subnets, no NAT gateway | No NAT gateway hourly or data-processing charges. The project deck estimated $33–66/month in NAT gateway charges before data processing. | Nodes have public IPs and no private-subnet boundary. Public IPv4 and applicable network transfer can still cost money. |
| One public load balancer | A single `ingress-nginx` entry point routes both apps by path, avoiding a second load balancer. The deck estimated $16–20/month for the one it kept. | Both apps share the ingress failure domain and routing rules. The app routes shown are HTTP on port 80, without TLS configured. |
| Right-size worker capacity | The demo used two `m7i-flex.large` nodes; the group config is desired/min 2, max 4. More VPC CNI pod slots than `t3.medium` lets the demo fit more pods per node rather than paying for extra nodes just for IP capacity. | Higher capacity per node is not a claim of cheaper instances. Nodes need spare capacity for failures and bursts; no autoscaler is wired in Terraform. The default is `m7i-flex.large`, the type the demo ran; `dev.tfvars.example` uses `t3.medium` on Spot. |
| PostgreSQL on EKS, no RDS | Three PostgreSQL StatefulSets use existing worker capacity and encrypted `gp3` volumes instead of adding a managed database bill. | Postgres takes CPU, RAM and storage from the cluster. Backups, restores, patching and failover are the team's responsibility. |
| Encrypted `gp3` by default | The four claims inherit `gp3` instead of `gp2`. `gp3` has a lower storage price per GiB than `gp2` and decouples performance from volume size, so extra capacity is not needed just for baseline I/O. | EBS volumes still cost money and live in one AZ. `WaitForFirstConsumer` picks the AZ at first binding; it does not make a volume portable between zones. |

Invoices, retained data, and the infrastructure that stayed out of scope.

| Decision | What it saves or avoids | Trade-off |
| :--- | :--- | :--- |
| Invoices on EBS, no S3 | Backend and worker share a 1 GiB encrypted `gp3` `invoice-storage` PVC at `/app/storage`; files go under `/app/storage/invoices`. No duplicate object copy, bucket administration or S3 requests. The S3 + IRSA module exists; it has `count = 0` with the flag off. | `ReadWriteOnce`: both mounts must be on one node and the volume is AZ-bound. No object versioning/lifecycle; deleting the claim deletes the volume, and the repos do not configure snapshots. S3 starts to make sense for cross-node access, retention rules or a life beyond the cluster. The app would need to write to S3. |
| Local Terraform state | One operator needs no separate state bucket or shared locking infrastructure. This avoids setup and backend resources; it is not a major dollar saving. | No shared source of truth, cross-machine lock or remote recovery copy. Move to a shared backend with locking before a second operator runs Terraform. |
| Keep the newest 15 images per ECR repo | A lifecycle policy removes older images in each of the eight repositories, limiting storage growth from repeated builds. | Less rollback history. An older image may need to be rebuilt or restored from another copy. |
| CloudWatch: control-plane logs only | API, audit and authenticator logs with 14-day retention. No CloudWatch agent or Container Insights configured in this stack. Pod metrics stay with Prometheus. | No CloudWatch application log history, and control-plane investigations have a 14-day window unless logs are exported separately. |
| Deferred the private-network alternative | Kept the public-subnet design instead of adopting the proposed NAT-per-AZ and VPC endpoint setup, which adds recurring network charges. | Gives up private worker subnets and private paths to AWS services. This overlaps with the no-NAT decision and is not a separate saving. |

Dollar figures come from the project deck. They are estimates for that design, not an AWS quote, a bill, or observed savings.

Still billed: EKS control plane, EC2 workers, the public load balancer, EBS and ECR storage, CloudWatch logs and applicable network charges.

## 5. Cross-cutting decisions

- **Environment from the workspace.** `local.env` falls back from `terraform.workspace`, and the cluster name is derived from it, so dev and prod are the same code with two states.
- **Tags set once.** `default_tags` sets `Project`, `Environment`, `Orchestrator`, `GitOps` and `ManagedBy` on taggable resources that support AWS provider default tags.
- **Feature flags instead of forks.** `enable_s3_invoices`, `enable_ingress_nginx`, `enable_argocd` and `enable_eso_irsa` gate the optional parts, so the same stack can be applied with less.
- **Cluster-scoped providers.** The `kubernetes` and `helm` providers authenticate with a token from `aws_eks_cluster_auth` and the cluster CA, so no kubeconfig file is required to apply.
- **State is local.** No backend block or shared state locking. That keeps setup simple for one operator, but is the first thing to change for a team.

## 6. Operating the stack

Run these checks from `terraform/`. Review the plan before applying; `validate` checks configuration, not a live deployment.

```bash
terraform fmt -check -recursive
terraform init
terraform validate
terraform workspace select prod || terraform workspace new prod

cp prod.tfvars.example prod.tfvars
terraform plan -var-file=prod.tfvars
terraform apply -var-file=prod.tfvars
```

`prod.tfvars` is gitignored; the `.example` files are the ones in git. For dev, copy `dev.tfvars.example` instead: `t3.medium` spot nodes, a `10.1.0.0/16` VPC, 7-day log retention. A plain `apply` with no `-var-file` builds real, billable resources from the defaults, so pass the file.

To check the code without touching AWS: `terraform init -backend=false` then `terraform validate`.

| Check after apply | Expected result |
| :--- | :--- |
| `aws eks update-kubeconfig --region eu-north-1 --name payops-prod-eks` | context added for `eu-north-1` |
| `kubectl get nodes` | 2 nodes, Ready |
| `kubectl get sc` | `gp3` default, `gp2` present but not default |
| `kubectl get pvc -A` | The 4 app claims are Bound after workloads start; other namespaces may have additional claims |
| `kubectl get svc -n ingress-nginx` | external hostname assigned, not pending |
| `kubectl get pods -n argocd` | Argo CD pods running |
| `kubectl -n external-secrets get sa external-secrets -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'` | the ARN from `terraform output eso_irsa_role_arn`, annotated after the Day 1 Ansible bootstrap |
| `aws ecr describe-repositories --region eu-north-1` | 8 project repositories, scan-on-push enabled |
| `aws logs describe-log-groups --region eu-north-1` | PayOps EKS log group, 14-day retention |

## 7. Known gaps and next steps

- **No remote state.** The next change is a shared S3 backend with state locking so operators can work against the same state.
- **The provider lock file was gitignored.** It is committed now (`.terraform.lock.hcl`, generated by `terraform init -backend=false`), so every machine resolves the same provider versions.
- **The External Secrets Operator role is defined, not applied.** Terraform creates the role and the scoped policy, and a fresh apply hands the ARN to Ansible. The running demo cluster was bootstrapped before the role existed, so the operator there still uses the role it was given.
- **Ingress ownership overlaps.** Terraform seeds `ingress-nginx` and the GitOps root also includes it. Choose one owner before enabling both paths.
- **Instance type is a variable, not a policy.** The default is `m7i-flex.large` to match the demo; `dev.tfvars.example` uses `t3.medium` on Spot. Apply the file you mean rather than relying on the default.
- **Public subnets only.** Next: private subnets with VPC endpoints for ECR, S3 and CloudWatch, and NAT only where required.
- **No autoscaler in Terraform.** The node group has explicit size bounds; no automatic scaling controller is defined here.

## 8. Appendix: how this lane was presented

This is the outline of the standalone 12-slide Cloud & IaC presentation. The project estimates and checked-in defaults are kept separate in the notes above.

- Open with the problem, not the tool: a real cluster on a student budget, six things it had to prove and three constraints it had to respect.
- Three tools, three time horizons: Terraform owns the cloud, Ansible runs once, Argo CD reconciles workloads from Git. Terraform hands Ansible the ESO role, and ingress ownership still needs a single owner.
- The modules and what each hands over, then the state decision: local today, remote with locking next.
- What one apply builds: 4 enabled modules, 2 subnets, 4 add-ons, 2 Helm releases, 8 ECR repositories, 2 nodes desired (max 4), about 15 minutes to rebuild the cluster, and no app secret values in Terraform configuration.
- Five trade-offs with money attached: NAT at $33–66 a month, load balancer at $16–20, no RDS bill, the node type chosen for its pod density, and invoice storage on a `ReadWriteOnce` volume.
- What runs versus what is open, and three next changes with real effort estimates.

The 15-minute rebuild is the deck's own figure, labelled as approximate, not a measurement. The cost figures are the deck's, not recomputed here.

> **Reviewing this repo?** Start with `modules/eks/main.tf` (OIDC provider, EBS CSI and ESO roles, `gp3` handover, Helm releases), `modules/vpc/main.tf` (the no-NAT network), and `modules/storage/main.tf` (the count-gated module and its trust policy).

---

Eyad Abouzaid
Cloud & Infrastructure as Code · PayOps, Q1

MIT licensed, see [LICENSE](LICENSE). The license covers this directory only; the submodules are separate repositories owned by their authors.
