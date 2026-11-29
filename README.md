# PayOps Modular Terraform Infrastructure

Production-aligned modular Terraform hierarchy for the **PayOps** B2B Payment Operations & B2C E-Commerce stack on AWS ECS Fargate (`eu-north-1`).

## Directory Structure

```text
payops-terraform/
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
    └── ecs/
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

## Post-Deployment Fixes Baked Into This Configuration

1. **ALB Path-Based Routing (`payops-alb`)**
   - `P10`: `/payops/api/*` -> `payops-tg` (`:3000`)
   - `P20`: `/payops/*` -> `b2b-frontend-tg` (`:80`)
   - `P28`: `/api/payments/checkout/*` -> `payops-tg` (`:3000`)
   - `P29`: `/checkout/success*`, `/checkout/cancel*` -> `b2c-web-tg` (`:3000`)
   - `P30`: `/pay/*`, `/api/payments*`, `/api/webhooks/endpoints*`, `/api/webhooks/deliveries*`, `/api/webhooks/test*` -> `b2c-gateway-tg` (`:3010`)
   - `P31`: `/checkout/*` -> HTTP `302` redirect to `/payops#{path}`
   - `P40`: `/*` -> `b2c-web-tg` (`:3000`)
2. **B2B -> Mock PSP & Checkout CORS (`payops-service`)**
   - `MOCK_STRIPE_URL` and `MOCK_PAYMO_URL` set to `http://b2b-mock-psp.internal:4001`
   - `CHECKOUT_ALLOWED_ORIGINS` set to `http://<alb_dns_name>`
3. **B2C -> B2B Checkout, Webhook & Invoice Wiring (`b2c-commerce`, `b2c-web`)**
   - `b2c-commerce`: `GATEWAY_URL=http://payops-backend.internal:3000`, `GATEWAY_PUBLIC_URL=http://<alb_dns_name>/payops`, `GATEWAY_API_KEY`, and matching `GATEWAY_WEBHOOK_SECRET`
   - `b2c-web`: `PAYOPS_URL=http://payops-backend.internal:3000` and `PAYOPS_API_KEY`
4. **Shared Amazon EFS for Invoice PDFs (`payops-invoices-efs`)**
   - Encrypted EFS with 2 subnet mount targets and self-referencing TCP `2049` on the ECS security group
   - Mounted with TLS (`transit_encryption = "ENABLED"`) at `/app/storage/invoices` on both `payops-service` and `b2b-worker`

## Usage

```bash
terraform init
terraform workspace select prod || terraform workspace new prod
terraform plan -var-file="environments/prod.tfvars"
terraform apply -var-file="environments/prod.tfvars"
```

After initial RDS creation, run one-off Fargate tasks for `npm run migrate` and `npm run seed` on `payops-task` to initialize `api_keys` and seed demo keys.
