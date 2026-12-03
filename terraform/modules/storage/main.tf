resource "aws_s3_bucket" "invoices" {
  bucket_prefix = "${var.project_name}-${var.environment}-invoices-"
  force_destroy = var.force_destroy

  tags = {
    Name = "${var.project_name}-${var.environment}-invoices"
  }
}

resource "aws_s3_bucket_ownership_controls" "invoices" {
  bucket = aws_s3_bucket.invoices.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "invoices" {
  bucket = aws_s3_bucket.invoices.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "invoices" {
  bucket = aws_s3_bucket.invoices.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "invoices" {
  bucket = aws_s3_bucket.invoices.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "invoices_irsa_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider_url}:sub"
      values   = ["system:serviceaccount:${var.b2b_namespace}:${var.invoices_service_account_name}"]
    }
    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider_url}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "invoices_irsa" {
  name               = "${var.cluster_name}-invoices-s3-role"
  assume_role_policy = data.aws_iam_policy_document.invoices_irsa_assume.json
}

data "aws_iam_policy_document" "invoices_s3_access" {
  statement {
    sid       = "ListInvoicesBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.invoices.arn]
  }

  statement {
    sid       = "ReadWriteInvoicesObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.invoices.arn}/*"]
  }
}

resource "aws_iam_policy" "invoices_s3" {
  name   = "${var.cluster_name}-invoices-s3-policy"
  policy = data.aws_iam_policy_document.invoices_s3_access.json
}

resource "aws_iam_role_policy_attachment" "invoices_s3" {
  role       = aws_iam_role.invoices_irsa.name
  policy_arn = aws_iam_policy.invoices_s3.arn
}
