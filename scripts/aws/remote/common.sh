# shellcheck shell=bash
# =============================================================================
# deploy.sh・backup.sh・restore.sh で共通に使う準備と関数
# =============================================================================
#
# このファイルは単独では実行しない。PC のスクリプト（scripts/aws/lib.ps1）が、
# deploy.sh などの前にくっつけて EC2 に送る。EC2 では管理者（root）として動く。
#
# PC 側から、次の環境変数が渡される（どれも秘密情報ではない。秘密情報はパラメータストアから読む）:
#   REGION                 AWS のリージョン
#   BUCKET                 消さない S3 バケット
#   DB_HOST                RDS の住所
#   DB_NAME                データベースの名前
#   DB_USER                データベースのユーザー名
#   DB_PASSWORD_PARAM      DB のパスワードを置いているパラメータの名前
#   SECRET_KEY_BASE_PARAM  Rails の秘密の鍵を置いているパラメータの名前
#   OWNER_LOGIN_ID_PARAM   ログインの ID を置いているパラメータの名前
#   OWNER_PASSWORD_PARAM   ログインのパスワードを置いているパラメータの名前

set -euo pipefail

APP_DIR="/opt/booktracker/app"
CONF_DIR="/etc/booktracker"
APP_ENV="$CONF_DIR/app.env"
# 相手が本物の RDS かを確かめるのに使う、RDS の証明書の束（AWS の公式の配布元から取る）
RDS_CA="$CONF_DIR/rds-ca.pem"
RDS_CA_URL="https://truststore.pki.rds.amazonaws.com/$REGION/$REGION-bundle.pem"
# 確かめ方。VERIFY_IDENTITY は、証明書が RDS の住所のものかまで確かめる。
# ふだんは変えない（手元の試験で、証明書の名前が RDS と違う MySQL を相手にするときだけ VERIFY_CA にする）
DB_SSL_MODE="${DB_SSL_MODE:-VERIFY_IDENTITY}"
# DB の退避と復元に使う MySQL 公式の道具。アプリと一緒に運ぶ（scripts/aws/build/build-api.sh）
MYSQL="$APP_DIR/bin-tools/mysql"
MYSQLDUMP="$APP_DIR/bin-tools/mysqldump"

# バックアップを置く場所（バケットの中）。いつも同じ名前で上書きし、古い版は S3 が管理する（infra/persistent/main.tf）
DUMP_KEY="backups/latest.sql.gz"
MANIFEST_KEY="backups/latest.json"

# 作業用のフォルダ。終わったら（失敗しても）消す。DB のパスワードを書いた接続の設定もここに置く
WORK="$(mktemp -d)"
chmod 700 "$WORK"
trap 'rm -rf "$WORK"' EXIT

log() { echo "[$(date '+%H:%M:%S')] $*"; }

read_parameter() {
  aws ssm get-parameter --name "$1" --with-decryption \
    --query Parameter.Value --output text --region "$REGION"
}

# 人がコンソールで入れるパラメータが、暗号化される種類（SecureString）かを確かめる。違えば 1 を返す。
# 「文字列（String）」で作っても読めてしまい、暗号化されていないことに気づけないため。
# 取り出すのはタイプだけ（値は画面にも記録にも出さない）
require_secure_string() {
  local type
  type="$(aws ssm get-parameter --name "$1" --query Parameter.Type --output text --region "$REGION")" \
    || { echo "    パラメータ $1 を読めません（ユーザーが入れる。infra/README.md）"; return 1; }
  if [ "$type" != "SecureString" ]; then
    echo "    パラメータ $1 のタイプが $type で、暗号化されていません。SecureString で作り直してから、deploy.ps1 を打ってください（infra/README.md の「ログインの ID とパスワード」）"
    return 1
  fi
}

# S3 にそのファイルがあるか。あれば 0、無ければ 1。
# 名指しで取り出すと、無いときに「無い」ではなく「権限が無い」が返りうるので、一覧で確かめる
s3_exists() {
  local found
  found="$(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "$1" \
    --query "length(Contents[?Key=='$1'] || \`[]\`)" --output text --region "$REGION")"
  [ "$found" = "1" ]
}

# ファイルの SHA-256 を base64 で返す（S3 のチェックサムと同じ形）。
sha256_b64() {
  openssl dgst -sha256 -binary "$1" | base64
}

# RDS の証明書の束を用意する（無いときだけ取ってくる）
ensure_rds_ca() {
  if [ ! -s "$RDS_CA" ]; then
    mkdir -p "$CONF_DIR"
    curl -fsS --retry 3 -o "$RDS_CA.tmp" "$RDS_CA_URL"
    grep -q 'BEGIN CERTIFICATE' "$RDS_CA.tmp"
    chmod 644 "$RDS_CA.tmp"
    mv "$RDS_CA.tmp" "$RDS_CA"
  fi
}

# mysql と mysqldump の接続の設定。パスワードをコマンドの引数に書くと、ほかのプロセスから見えるので、
# 自分だけが読めるファイルに書いて渡す。接続は暗号化し、相手が本物の RDS かを確かめる
DB_CNF="$WORK/db.cnf"
prepare_db_client() {
  ensure_rds_ca
  [ -x "$MYSQL" ] || { echo "    DB の道具（$MYSQL）がありません。先にアプリを載せてください（deploy.ps1）"; exit 1; }
  local password
  password="$(read_parameter "$DB_PASSWORD_PARAM")"
  ( umask 077
    printf '[client]\nhost=%s\nuser=%s\npassword="%s"\nssl-mode=%s\nssl-ca=%s\ndefault-character-set=utf8mb4\n' \
      "$DB_HOST" "$DB_USER" "$password" "$DB_SSL_MODE" "$RDS_CA" > "$DB_CNF" )
}

# SQL を1つ実行して、結果を見出しなしで返す
sql() {
  "$MYSQL" --defaults-extra-file="$DB_CNF" -N -B "$DB_NAME" -e "$1"
}

# アプリの表の数
count_tables() {
  sql "SELECT count(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE'"
}

# 表ごとの行数を JSON で返す。例: {"books": 52, "series": 4, ...}
# information_schema の行数は見積もりなので使わず、表ごとに count(*) で数える。表の名前は決め打ちにしない
count_rows_json() {
  local tables t first=1
  tables="$(sql "SELECT table_name FROM information_schema.tables WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE' ORDER BY table_name")"
  printf '{'
  for t in $tables; do
    [ $first -eq 1 ] || printf ', '
    first=0
    printf '"%s": %s' "$t" "$(sql "SELECT count(*) FROM \`$t\`")"
  done
  printf '}'
}

# Rails のコマンドを、アプリの利用者（booktracker）として、秘密情報を環境変数に入れて実行する。
# 秘密情報はファイルに書かない（run.sh と同じ読み方）
rails_task() {
  local db_password secret_key_base
  db_password="$(read_parameter "$DB_PASSWORD_PARAM")"
  secret_key_base="$(read_parameter "$SECRET_KEY_BASE_PARAM")"
  ( set -a
    # shellcheck disable=SC1090
    . "$APP_ENV"
    set +a
    cd "$APP_DIR"
    DB_PASSWORD="$db_password" SECRET_KEY_BASE="$secret_key_base" \
      runuser -u booktracker --preserve-environment -- bundle exec rails "$@" )
}
