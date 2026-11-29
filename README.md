# PayOps Modular Terraform Infrastructure (Amazon EKS Edition)

Modular Terraform hierarchy for the **PayOps** B2B (`payops-control`) and B2C (`payops`) platform on **Amazon EKS (`eu-north-1`)**, aligned with the Kubernetes deployment requirements and application code fixes.

## Directory Structure (20 Files)

```text
payops-terraform-eks/
├── main.tf
├── variables.tf
├── providers.tf
├── outputs.tf
├── .gitignore
├── README.md
├── environments/
│   ├── prod.tfvars
│   └── dev.tfvars
└── modules/
    ├── vpc/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── security/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── data/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── eks/
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

## Deployment & Handoff Steps

```bash
# 1. Offline validation
terraform fmt -check -recursive
terraform init -backend=false
terraform validate

# 2. Provision EKS, VPC, RDS, EFS, EFS CSI Driver, and AWS Load Balancer Controller
terraform init
terraform workspace select prod || terraform workspace new prod
terraform plan -var-file="environments/prod.tfvars"
terraform apply -var-file="environments/prod.tfvars"

# 3. Configure kubectl & verify kube-system add-ons
$(terraform output -raw configure_kubectl)
kubectl get pods -n kube-system
```
