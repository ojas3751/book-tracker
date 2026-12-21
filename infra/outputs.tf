# =============================================================================
# 出力（apply の後に表示する値）
# =============================================================================
#
# apply が終わると、ここに書いた値が画面に表示される。
# 後から見たいときは terraform output で表示できる。
# 秘密情報（パスワードや鍵）そのものは出さない。置き場所の名前だけを出す。

output "instance_id" {
  description = "EC2 の ID。Session Manager で入るときに使う"
  value       = aws_instance.web.id
}

output "web_url" {
  description = "アプリの URL。自分の IP からだけ開ける"
  value       = "http://${aws_instance.web.public_ip}/"
}

output "session_manager_command" {
  description = "サーバーに入るコマンド（Session Manager プラグインが必要）"
  value       = "aws ssm start-session --target ${aws_instance.web.id} --region ${var.region}"
}

output "db_endpoint" {
  description = "RDS の住所（VPC の中からだけ使える）"
  value       = aws_db_instance.main.address
}

# 以下は、載せるスクリプトと、退避・復元のスクリプト（scripts/aws/）が読む値。
output "region" {
  description = "AWS のリージョン"
  value       = var.region
}

output "amazon_linux_release" {
  description = "EC2 の Amazon Linux の版（.amazon-linux-version から読んだもの）"
  value       = local.amazon_linux_release
}

output "db_identifier" {
  description = "RDS の名前"
  value       = aws_db_instance.main.identifier
}

output "db_name" {
  description = "データベースの名前"
  value       = aws_db_instance.main.db_name
}

output "db_username" {
  description = "データベースのユーザー名"
  value       = aws_db_instance.main.username
}

output "db_password_parameter" {
  description = "DB のパスワードを置いているパラメータストアの名前（パスワードそのものではない）"
  value       = aws_ssm_parameter.db_password.name
}

# ログインの ID とパスワード。値はユーザーがパラメータストアに入れる（M1-11。infra/README.md）。
# Terraform では作らない（値を Terraform に渡さずに済むように）。ここでは名前だけを決めて渡す
output "owner_login_id_parameter" {
  description = "ログインの ID を置くパラメータストアの名前（ID そのものではない）"
  value       = "/${var.name_prefix}/owner/login_id"
}

output "owner_password_parameter" {
  description = "ログインのパスワードを置くパラメータストアの名前（パスワードそのものではない）"
  value       = "/${var.name_prefix}/owner/password"
}

output "secret_key_base_parameter" {
  description = "Rails の秘密の鍵を置いているパラメータストアの名前（infra/persistent で作ったもの）"
  value       = local.secret_key_base_parameter
}

output "bucket_name" {
  description = "消さない S3 バケットの名前（infra/persistent で作ったもの）"
  value       = local.bucket_name
}

output "log_group_name" {
  description = "Rails のエラーの記録を送る先（infra/persistent で作ったもの）"
  value       = local.log_group_name
}
