output "invoices_bucket_name" {
  value = aws_s3_bucket.invoices.id
}

output "invoices_bucket_arn" {
  value = aws_s3_bucket.invoices.arn
}

output "invoices_irsa_role_arn" {
  value = aws_iam_role.invoices_irsa.arn
}
