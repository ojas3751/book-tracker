# =============================================================================
# Rails の秘密の鍵（secret_key_base）
# =============================================================================
#
# Rails が、ログインの Cookie に署名するのに使う鍵（要件定義書 7.5）。
# 作って消す方（infra）で毎回作ると、環境を作り直すたびに鍵が変わり、ログインし直すことになる。
# ログインは「最後に使ってから30日」続く設計なので、こちらで一度だけ作り、ずっと同じ鍵を使う。
#
# 注意：この鍵は Terraform の記録（terraform.tfstate）に、そのままの形で書かれる。
# state は PC の中にあり、.gitignore で Git から外してある。state を人に渡したり、
# どこかに貼り付けたりしないこと。
#
# 鍵を変えたいとき（漏れたおそれがあるときなど）は、terraform apply -replace=random_password.secret_key_base を打つ。
# 変えると、ログイン中の状態はすべて切れる。

# 英数字で128文字。Rails が自分で作る鍵（bin/rails secret。16進数で128文字）と同じ長さ。
# random_id は使わない。値が秘密として扱われず、plan や apply の画面に [id=...] として鍵がそのまま出るため。
resource "random_password" "secret_key_base" {
  length  = 128
  special = false # 記号を使わない。環境変数に入れたときに、記号の意味で誤解されないようにするため
}

# EC2 が読めるように、パラメータストアに暗号化して置く。
# 「標準」の種類は無料。暗号化には AWS が用意した鍵（aws/ssm）を使い、これも無料。
resource "aws_ssm_parameter" "secret_key_base" {
  name        = "/${var.name_prefix}/rails/secret_key_base"
  description = "Rails secret_key_base for booktracker"
  type        = "SecureString"
  value       = random_password.secret_key_base.result
}
