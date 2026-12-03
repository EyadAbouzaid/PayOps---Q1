# PayOps Modular Terraform Infrastructure — Verified v4 (EKS + ECR + Default gp3 EBS + NGINX Regex + Argo CD)

Modular Terraform stack (`v4`) verified directly against the **PayOps (`payops-control`)** and **Ecommerce (`ecommerce`)** Kubernetes/GitOps audit.

## Key Alignments Added in v4 From the Verification Audit
1. **8 Dedicated ECR Repositories (`modules/ecr`):** Matches the exact 1-repo-per-service structure (`payops-backend`, `payops-worker`, `payops-frontend`, `payops-mock-psp`, `ecommerce-commerce`, `ecommerce-identity`, `ecommerce-web`, `ecommerce-worker`) with scan-on-push and lifecycle retention (last 15 images).
2. **Default `gp3` StorageClass (`ebs.csi.aws.com` + `WaitForFirstConsumer`):** None of the 4 PVCs (`postgres`, `commerce-db`, `identity-db`, `invoice-storage`) specify `storageClassName`. Terraform automatically demotes the legacy in-tree `gp2` default and marks `gp3` (`ebs.csi.aws.com`) as the cluster default so PVCs bind immediately in the right AZ.
3. **NGINX Ingress Regex Compatibility:** Sets `controller.config.strict-validate-path-type = "false"` and `use-forwarded-headers = "true"` so the B2C `ImplementationSpecific` negative-lookahead regex paths (`/(?!api...)`) pass NGINX admission validation.
4. **Invoice Storage Toggle (`enable_s3_invoices = false` by default):** Because `@aws-sdk/client-s3` is not yet implemented in `invoiceHandler.js` / `invoices.js`, `invoice-storage` uses EBS (`gp3`) out of the box, while keeping `modules/storage` (S3 + IRSA) ready behind a single flag (`enable_s3_invoices = true`) if S3 code is added later.
5. **Verified Namespaces:** Aligned to `payops-control` (B2B) and `ecommerce` (B2C).

## Validation & Deployment

```bash
terraform fmt -check -recursive
terraform init -backend=false
terraform validate

terraform init
terraform workspace select prod || terraform workspace new prod
terraform plan -var-file="environments/prod.tfvars"
terraform apply -var-file="environments/prod.tfvars"
```
