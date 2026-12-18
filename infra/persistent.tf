# =============================================================================
# 消さない方（infra/persistent）で作ったものを使うための設定
# =============================================================================
#
# S3 バケット、エラーの記録の置き場、Rails の秘密の鍵は infra/persistent で作る。
# ここでは、それを使うための「通り道」と「権限」だけを作る。どれも無料。
#
# 先に infra/persistent で apply しておく必要がある（README）。

# infra/persistent の記録（state）から、名前を読む。
# 名前をコードに書かずに済み、persistent 側で名前が変わっても追いかけられる。
data "terraform_remote_state" "persistent" {
  backend = "local"

  config = {
    path = "${path.module}/persistent/terraform.tfstate"
  }
}

locals {
  bucket_name               = data.terraform_remote_state.persistent.outputs.bucket_name
  bucket_arn                = data.terraform_remote_state.persistent.outputs.bucket_arn
  log_group_name            = data.terraform_remote_state.persistent.outputs.log_group_name
  log_group_arn             = data.terraform_remote_state.persistent.outputs.log_group_arn
  secret_key_base_parameter = data.terraform_remote_state.persistent.outputs.secret_key_base_parameter
}

# S3 への近道（ゲートウェイエンドポイント）。
# EC2 から S3 への通信が、インターネットの出入口を通らず、VPC の中から直接届くようになる。
# 公式ドキュメントで「追加料金なし」と明記されている。
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"

  # EC2 が置かれているサブネットの経路の表に、「S3 行きはここへ」という経路が自動で足される。
  route_table_ids = [aws_route_table.public.id]

  tags = {
    Name = "${var.name_prefix}-s3"
  }
}

# -----------------------------------------------------------------------------
# EC2 に、S3 バケットの決まった場所だけを使う権限を持たせる
# -----------------------------------------------------------------------------
#
#   backups/    読み書きする（DB の退避と復元。scripts/aws/remote/backup.sh、restore.sh）
#   artifacts/  読むだけ（PC で組み立てたアプリを取り出す。置くのは PC の作業者ユーザー）
#   covers/     まだ持たせない（表紙の画像。M7 で足す）
#
# 消す権限は持たせない（古い版は S3 のライフサイクルルールが消す）。

resource "aws_iam_role_policy" "bucket" {
  name = "bucket"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # DB の退避を置く・取り出す（版を指定して取り出すことも含む）
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:GetObjectVersion",
        ]
        Resource = "${local.bucket_arn}/backups/*"
      },
      {
        # アプリのファイルを取り出す
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
        ]
        Resource = "${local.bucket_arn}/artifacts/*"
      },
      {
        # backups/ と artifacts/ の中にファイルがあるかを調べる
        # ファイルを名指しで取り出すと、無いときに「無い」ではなく「権限が無い」が返りうるので、あるかどうかはこの一覧で確かめる（scripts/aws/）
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.bucket_arn
        Condition = {
          StringLike = { "s3:prefix" = ["backups/*", "artifacts/*"] }
        }
      },
    ]
  })
}

# -----------------------------------------------------------------------------
# EC2 に、エラーの記録を CloudWatch Logs に送る権限を持たせる
# -----------------------------------------------------------------------------
#
# EC2 の中の CloudWatch エージェントが、Rails の記録のファイルを読んで送る（ec2-setup/）。
# 送れるのは、このプロジェクトのロググループ1つだけ。ロググループを作る・消す権限は持たせない。

resource "aws_iam_role_policy" "logs" {
  name = "logs"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams",
        ]
        Resource = [
          local.log_group_arn,
          "${local.log_group_arn}:log-stream:*",
        ]
      },
    ]
  })
}
