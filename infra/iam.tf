# =============================================================================
# EC2 に持たせる権限（IAM ロール）
# =============================================================================
#
# サーバー自身が AWS の機能を使うための権限。ここでは、Session Manager と、
# パラメータストアの秘密情報を読むこと。S3 と CloudWatch Logs の権限は persistent.tf にある。
# Session Manager を使うと、SSH の入口を開けずに、コマンドからサーバーに入れる。
#
# 仕組みは3段:
#   ロール                     … 「誰がこの権限を使ってよいか」と「何をしてよいか」
#   ポリシーの紐付け           … ロールに、AWS が用意した Session Manager 用の権限を付ける
#   インスタンスプロファイル   … ロールを EC2 に渡すための入れ物（EC2 にはこれを指定する）
#
# 名前は必ず booktracker- で始める。作業者ユーザー（booktracker-worker）が作ってよい
# ロールを、名前の先頭がこれのものに限っているため（iam/booktracker-worker-policy.json）。

resource "aws_iam_role" "ec2" {
  name        = "${var.name_prefix}-ec2"
  description = "EC2 role for booktracker"

  # 信頼ポリシー：このロールを使ってよいのは、EC2 のサービスだけ。
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "ec2.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

# AWS が用意している、Session Manager に必要な権限。
# この中に、アカウントの「すべての」パラメータを読む許可も入っているので、下の read-parameters で禁止して狭める。
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# パラメータストアの秘密情報を読む権限。
# 読めるのは /booktracker/ の下だけ。
# 許可（Allow）を絞るだけでは足りない。上の Session Manager 用の権限が、すべてのパラメータを読むことを
# 許しているので、同じアカウントのほかのアプリの秘密情報まで読めてしまう。
# そのため、/booktracker/ の下以外を読むことを、明示して禁止（Deny）する。禁止は、どの許可よりも優先される。
#
# /booktracker/ の下には、次のものが置かれる:
#   /booktracker/db/password              DB のパスワード（rds.tf が作る）
#   /booktracker/rails/secret_key_base    Rails の秘密の鍵（infra/persistent が作る）
#   /booktracker/owner/...                ログインの ID とパスワード（M1-11 でユーザーが入れる）
#   楽天 API のキー                       M2 で足す
# 復号に使う鍵（aws/ssm）は AWS が用意したもので、同じアカウントの中から
# パラメータストア経由で使う分には、ここで別に許可しなくてよい。
data "aws_caller_identity" "current" {}

locals {
  own_parameters_arn = "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter/${var.name_prefix}/*"
}

resource "aws_iam_role_policy" "read_parameters" {
  name = "read-parameters"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
        ]
        Resource = local.own_parameters_arn
      },
      {
        # ssm:GetParameter* は、GetParameter・GetParameters・GetParametersByPath・GetParameterHistory に当たる
        Effect      = "Deny"
        Action      = "ssm:GetParameter*"
        NotResource = local.own_parameters_arn
      },
    ]
  })
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${var.name_prefix}-ec2"
  role = aws_iam_role.ec2.name
}
