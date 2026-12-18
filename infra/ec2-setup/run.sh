#!/bin/bash
# =============================================================================
# Rails の起動（EC2 の /opt/booktracker/run.sh になる。booktracker-api.service が呼ぶ）
# =============================================================================
#
# 秘密情報を、起動するたびにパラメータストアから読む（要件定義書 7.4）。
# ファイルには書かないので、ディスクにもログにも残らない。
#
# 秘密情報ではない値は /etc/booktracker/app.env から環境変数として来る（載せるスクリプト scripts/aws/remote/deploy.sh が書く）:
#   REGION                 AWS のリージョン
#   DB_PASSWORD_PARAM      DB のパスワードを置いているパラメータの名前
#   SECRET_KEY_BASE_PARAM  Rails の秘密の鍵を置いているパラメータの名前
#   ほかに、Rails がそのまま読む値（RAILS_ENV、DB_HOST、DB_NAME、DB_USERNAME など）
set -euo pipefail

read_parameter() {
  aws ssm get-parameter --name "$1" --with-decryption \
    --query Parameter.Value --output text --region "$REGION"
}

DB_PASSWORD="$(read_parameter "$DB_PASSWORD_PARAM")"
SECRET_KEY_BASE="$(read_parameter "$SECRET_KEY_BASE_PARAM")"
export DB_PASSWORD SECRET_KEY_BASE

# exec で Rails（Puma）に入れ替わる（systemd が Puma を直接見張れるように）
cd /opt/booktracker/app
exec bundle exec puma -C config/puma.rb
