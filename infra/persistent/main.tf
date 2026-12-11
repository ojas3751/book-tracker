# =============================================================================
# 消さない S3 バケット（DB の退避・アプリの置き場・表紙の画像）
# =============================================================================
#
# 中の置き場所（プレフィックス）を3つに分ける:
#   backups/    DB の中身を書き出したファイル。最新と1つ前の2世代だけ残す（M1-10 の stop で置く）
#   artifacts/  PC で組み立てたアプリ（Rails と画面）。最新と1つ前の2世代だけ残す（M1-10 の deploy で置く）
#   covers/     手で入力した本の表紙の画像。消さない（M7。Rails が読み書きする権限も M7 で足す）
#
# 料金は置いた量だけ（$0.025 / GB・月）。
#
# 2世代だけ残す仕組み（TaskManagement と同じ）:
#   ・いつも同じ名前で上書きする
#   ・バージョニングを有効にして、上書きされた「1つ前の版」を S3 に残させる
#   ・ライフサイクルルールで、それより古い版を S3 に自動で消させる

# バケットの名前は、世界中の S3 で重ならないものにする必要がある。
# アカウント ID を名前に入れると公開のリポジトリから分かってしまうので、ランダムな文字を付ける。
resource "random_id" "bucket_suffix" {
  byte_length = 4 # 16進数で 8 文字
}

resource "aws_s3_bucket" "main" {
  bucket = "${var.name_prefix}-data-${random_id.bucket_suffix.hex}"

  # 中にファイルが残っていたら、バケットを消せないようにする（既定どおり）
  force_destroy = false

  lifecycle {
    # このフォルダで terraform destroy を打っても、バケットを消さずにエラーで止める。
    # 本当に消したいときは、この行を消してから destroy する（データを PC に落としてから）。
    prevent_destroy = true
  }
}

# インターネットに公開しない（すべての「公開」の設定を禁止する）。
# 表紙の画像も公開せず、Rails が期限付きの URL を出して表示する（要件定義書 7.4）。
resource "aws_s3_bucket_public_access_block" "main" {
  bucket = aws_s3_bucket.main.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 置いたファイルを暗号化する。S3 が管理する鍵（SSE-S3）を使い、追加料金はかからない。
resource "aws_s3_bucket_server_side_encryption_configuration" "main" {
  bucket = aws_s3_bucket.main.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# バージョニング：同じ名前で上書きしても、前の版を消さずに残す。
resource "aws_s3_bucket_versioning" "main" {
  bucket = aws_s3_bucket.main.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ライフサイクルルール：backups/ と artifacts/ の古い版を自動で消す。
# covers/ にはルールを付けない（消さない）。表紙を差し替えたときの古い版の扱いは M7 で決める。
resource "aws_s3_bucket_lifecycle_configuration" "main" {
  bucket = aws_s3_bucket.main.id

  # バージョニングを有効にしてから設定する
  depends_on = [aws_s3_bucket_versioning.main]

  dynamic "rule" {
    for_each = {
      keep-two-backups    = "backups/"
      keep-two-app-builds = "artifacts/"
    }

    content {
      id     = rule.key
      status = "Enabled"

      filter {
        prefix = rule.value
      }

      # 「1つ前の版」より古い版を消す。
      # S3 の決まりで、版が古くなってから1日以上たったものだけが消える対象になる。
      # そのため、1日に何回も置いた日は、一時的に3世代以上残ることがある（料金はわずか）。
      noncurrent_version_expiration {
        noncurrent_days           = 1
        newer_noncurrent_versions = 1
      }

      # アップロードが途中で失敗して残った断片を、1日で片付ける
      abort_incomplete_multipart_upload {
        days_after_initiation = 1
      }
    }
  }
}
