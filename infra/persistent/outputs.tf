# infra（作業のたびに作って消す側）は、このファイルの値を、この state から読む。
# 名前をコードに書かずに済む。

output "bucket_name" {
  description = "消さない S3 バケットの名前"
  value       = aws_s3_bucket.main.bucket
}

output "bucket_arn" {
  description = "消さない S3 バケットの ARN（AWS の中での住所）"
  value       = aws_s3_bucket.main.arn
}

output "log_group_name" {
  description = "Rails のエラーの記録を送る先（CloudWatch Logs のロググループ）"
  value       = aws_cloudwatch_log_group.rails.name
}

output "log_group_arn" {
  description = "Rails のエラーの記録を送る先の ARN"
  value       = aws_cloudwatch_log_group.rails.arn
}

output "secret_key_base_parameter" {
  description = "Rails の秘密の鍵を置いているパラメータストアの名前（鍵そのものではない）"
  value       = aws_ssm_parameter.secret_key_base.name
}
