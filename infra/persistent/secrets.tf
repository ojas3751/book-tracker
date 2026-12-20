# =============================================================================
# Rails の秘密の鍵（secret_key_base）
# =============================================================================
#
# Rails が、ログインの Cookie に署名するのに使う鍵（要件定義書 7.5）。
# 作って消す方（infra）で毎回作ると、環境を作り直すたびに鍵が変わり、ログインし直すことになる。
# ログインは「最後に使ってから30日」続く設計なので、こちらで一度だけ作り、ずっと同じ鍵を使う。
#
# 鍵は Terraform の記録（terraform.tfstate）にも、plan の結果にも残らない。
#   ephemeral  … 実行している間だけ持ち、記録しないもの
#   value_wo   … 書き込むだけで、記録しない項目（write-only）
# 記録しないので、Terraform は値が変わったかを見分けられない。代わりに番号（version）を
# 見て、番号が変わったときだけ書き込み直す。乱数は実行のたびに別の値になるが、番号が
# 同じ間はパラメータストアの値は変わらない。
#
# 鍵を変えたいとき（漏れたおそれがあるときなど）は、下の番号を1つ上げて apply する。
# 変えると、ログイン中の状態はすべて切れる。
# 下の aws_ssm_parameter の、タグ以外（説明など）を変えるときも番号を上げる。上げないと、
# 空の値を書こうとして apply が失敗する見込み（このときも鍵は新しくなる）。
locals {
  secret_key_base_version = 1
}

# 英数字で128文字。Rails が自分で作る鍵（bin/rails secret。16進数で128文字）と同じ長さ。
ephemeral "random_password" "secret_key_base" {
  length  = 128
  special = false # 記号を使わない。環境変数に入れたときに、記号の意味で誤解されないようにするため
}

# EC2 が読めるように、パラメータストアに暗号化して置く。
# 「標準」の種類は無料。暗号化には AWS が用意した鍵（aws/ssm）を使い、これも無料。
resource "aws_ssm_parameter" "secret_key_base" {
  name             = "/${var.name_prefix}/rails/secret_key_base"
  description      = "Rails secret_key_base for booktracker"
  type             = "SecureString"
  value_wo         = ephemeral.random_password.secret_key_base.result
  value_wo_version = local.secret_key_base_version
}
