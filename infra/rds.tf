# =============================================================================
# RDS（データベース）
# =============================================================================
#
# AWS がデータベース専用のサーバーを用意し、管理してくれるサービス。
# PC では Docker で MySQL を動かしているが、AWS ではこれを使う。
#
# 料金がかかるのはここ（動かしている間だけ）:
#   RDS 本体（db.t3.micro）、RDS のディスク（gp3 20GB）
#
# destroy すると、RDS もその中のデータも消える。そのため、作業の終わりは
# S3 に退避してから destroy する（scripts/aws/stop.ps1 を使う。terraform destroy を直接打たない）。
#
# 文字の扱い（文字コードと照合順序）は、RDS の既定のまま。MySQL 9.7 の既定（utf8mb4）は
# 手元の Docker と同じで、日本語の比べ方を変えたい列は、マイグレーションで列ごとに指定している。

# -----------------------------------------------------------------------------
# パスワード
# -----------------------------------------------------------------------------
#
# Terraform が乱数でパスワードを作り、パラメータストアに置いてから、RDS に設定する。
# 人が考えたパスワードをファイルに書かずに済む。環境を作るたびに新しいパスワードになる。
#
# パスワードは Terraform の記録（terraform.tfstate）にも、plan の結果にも残らない。
# そのために、次の2つを使う。
#   ephemeral  … 実行している間だけ持ち、記録しないもの
#   〜_wo      … 書き込むだけで、記録しない項目（write-only）
# 記録しないので、Terraform は値が変わったかを見分けられない。代わりに番号（version）を
# 見て、番号が変わったときだけ書き込み直す。
#
# 乱数は実行のたびに別の値になる。そのため RDS には、乱数ではなく、パラメータストアから
# 読み直した値を渡す。新しく作る途中で失敗してやり直しても、2つの置き場の値が食い違わない。

locals {
  # パスワードを作り直したいときは、この番号を1つ上げて apply する（両方が新しい値になる）。
  # 下の aws_ssm_parameter の、タグ以外（説明など）を変えるときも上げる。上げないと、
  # 空の値を書こうとして apply が失敗する見込み。
  db_password_version = 1
}

ephemeral "random_password" "db" {
  length = 32
  # 記号を使わない。RDS が使えない記号（/ " @ と空白）を避けるのと、
  # 接続の設定に入れたときに、記号の意味で誤解されないようにするため。
  special = false
}

# EC2 がパスワードを読めるように、AWS のパラメータストア（設定値の置き場）に暗号化して置く。
# 「標準」の種類は無料。暗号化には AWS が用意した鍵（aws/ssm）を使い、これも無料。
resource "aws_ssm_parameter" "db_password" {
  name             = "/${var.name_prefix}/db/password"
  description      = "Master password for the booktracker RDS instance"
  type             = "SecureString" # 暗号化して保存する種類
  value_wo         = ephemeral.random_password.db.result
  value_wo_version = local.db_password_version
}

# 置いた値を読み直す。RDS に渡すためだけに使う。
ephemeral "aws_ssm_parameter" "db_password" {
  arn = aws_ssm_parameter.db_password.arn
}

# -----------------------------------------------------------------------------
# DB サブネットグループ
# -----------------------------------------------------------------------------
#
# 「RDS を、この2つのプライベートサブネットのどちらかに置く」という指定（network.tf）。

resource "aws_db_subnet_group" "main" {
  name        = "${var.name_prefix}-db"
  description = "Private subnets for the booktracker RDS instance"
  subnet_ids  = [aws_subnet.private_a.id, aws_subnet.private_c.id]
}

# -----------------------------------------------------------------------------
# RDS 本体
# -----------------------------------------------------------------------------

resource "aws_db_instance" "main" {
  identifier = "${var.name_prefix}-db"

  engine         = "mysql"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  # 小さい版の自動の更新をしない。手元の Docker と版をそろえておくため。
  # 上げるときは、手元と variables.tf の両方を変える。
  auto_minor_version_upgrade = false

  # データベースの名前は、手元（backend/config/database.yml）と同じにする。
  # ユーザー名は、手元は root だが、ここでは RDS の管理者のユーザーとして作る。
  db_name  = "book_tracker"
  username = "booktracker"
  # パスワードは記録に残さない項目で渡す（上の「パスワード」の説明）。
  password_wo         = ephemeral.aws_ssm_parameter.db_password.value
  password_wo_version = local.db_password_version

  # ディスク：gp3 の最小（MySQL では 20GiB）。保存するデータは暗号化する（追加料金なし）。
  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  # 置き場所：プライベートサブネット、RDS の門番、EC2 と同じアベイラビリティゾーン。
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  availability_zone      = "${var.region}a"
  publicly_accessible    = false # インターネットから直接つながる住所を持たせない

  # 1か所だけに置く。2か所（Multi-AZ）にすると、料金が2倍になる。
  multi_az = false

  # 自動バックアップを使わない。データは自分で S3 に退避する（scripts/aws/stop.ps1）。
  # 使わないほうが、作るのも早くなる。
  backup_retention_period  = 0
  delete_automated_backups = true

  # destroy のときに、消す前の写し（スナップショット）を取らない。データは S3 に退避している。
  skip_final_snapshot = true

  # 作業のたびに消す運用なので、削除の保護はかけない。
  deletion_protection = false

  # 設定を変えたら、次の保守の時間を待たずにすぐ反映する。
  apply_immediately = true

  # 料金がかかる追加の監視機能は使わない。
  performance_insights_enabled = false
  monitoring_interval          = 0

  tags = {
    Name = "${var.name_prefix}-db"
  }
}
