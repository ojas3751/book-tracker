# =============================================================================
# Terraform 本体と、AWS を操作する部品（プロバイダ）の設定
# =============================================================================
#
# このフォルダ（infra/persistent）は、infra とは別の Terraform。
# 記録（state）も別のファイルになるので、infra で terraform destroy しても、
# ここで作ったもの（S3 バケット、エラーの記録の置き場、Rails の秘密の鍵）は消えない。

terraform {
  required_version = "~> 1.16"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.68"
    }

    # バケットの名前の末尾に付ける文字と、Rails の秘密の鍵を作るのに使う
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

provider "aws" {
  region = var.region

  # どの鍵（プロファイル）を使うかは書かない。実行するときに AWS_PROFILE で指定する。
  # 書くとその鍵で動くことが決まってしまい、AI が読み取り専用で plan を実行できなくなる。

  default_tags {
    tags = {
      Project   = "booktracker"
      ManagedBy = "terraform"
      Lifetime  = "persistent" # 作業のたびに消さないもの、という目印
    }
  }
}
