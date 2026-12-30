# shellcheck shell=bash
# =============================================================================
# アプリの入れ替え：S3 のアプリ（Rails と画面）を取り出し、DB を新しい形にして、起動する
# （EC2 の中で実行される）
# =============================================================================
#
# common.sh の後ろにつなげて送られる。作業の始め（start.ps1）のときは、間に restore.sh も入り、
# RESTORE=1 が渡される（DB の書き戻しを、アプリのファイルを置いた後、マイグレーションの前に行う）。
# アプリは、PC の deploy.ps1 が S3 の artifacts/ に置いたもの。記録（latest.json）に書かれた版を使う。
#
# 最後に「DEPLOY_OK」と出たときだけ、成功。
#   DEPLOY_NO_ARTIFACT       S3 にアプリがまだ無い（PC で deploy.ps1 を一度実行する）
#   DEPLOY_VERSION_MISMATCH  組み立てたときと EC2 で、Amazon Linux か Ruby の版が違う（要件定義書 7.4）
#   （それ以外で終わったら失敗。ログを表示する）
#
# DB の表の形を変える（マイグレーションがある）ときは、変える直前に DB の写しを EC2 の中に1つ取る
# （$PRE_MIGRATE_DUMP）。MySQL は表の形の変更を取り消せないので、途中で失敗したときに戻せるようにするため。
# 写しは次のマイグレーションのときに上書きされ、EC2 を消すと一緒に消える。

APP_MANIFEST_KEY="artifacts/latest.json"
API_KEY="artifacts/api.tar.gz"
WEB_KEY="artifacts/web.tar.gz"
WEB_DIR="/usr/share/nginx/booktracker"
PRE_MIGRATE_DUMP="/var/lib/booktracker/before-migrate.sql.gz"
# Rails が応答するまで待つ時間（秒）。作った直後の EC2 は CPU が遅い
START_TIMEOUT=300

# 1. アプリの記録を読む ---------------------------------------------------------
log "1/8 S3 にあるアプリの記録を読みます"
if ! s3_exists "$APP_MANIFEST_KEY"; then
  echo "    S3 にアプリがまだありません。PC で deploy.ps1 を実行してください"
  echo "DEPLOY_NO_ARTIFACT"
  exit 1
fi
aws s3 cp "s3://$BUCKET/$APP_MANIFEST_KEY" "$WORK/app.json" --region "$REGION" --only-show-errors
read -r api_ver api_sha web_ver web_sha commit built_at build_al build_ruby < <(python3 - "$WORK/app.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
print(m["api"]["version_id"], m["api"]["sha256_b64"], m["web"]["version_id"], m["web"]["sha256_b64"],
      m["commit"], m["built_at"], m["build"]["amazon_linux_release"], m["build"]["ruby_package"])
PY
)
echo "    組み立てたコミット: $commit（$built_at）"

# 2. 版を照らし合わせる（要件定義書 7.4） ----------------------------------------
# 組み立てたときと違う OS や Ruby で動かすと、C で書かれた部品が読み込めないことがある。
# 違えば、入れ替えずに止める
log "2/8 組み立てたときと、この EC2 の版を照らし合わせます"
ec2_al="$(rpm -q --qf '%{VERSION}.%{RELEASE}' system-release | sed 's/\.amzn2023$//')"
ec2_ruby="ruby4.0-$(rpm -q --qf '%{VERSION}-%{RELEASE}' ruby4.0)"
echo "    Amazon Linux: 組み立て $build_al / EC2 $ec2_al"
echo "    Ruby: 組み立て $build_ruby / EC2 $ec2_ruby"
if [ "$build_al" != "$ec2_al" ] || [ "$build_ruby" != "$ec2_ruby" ]; then
  echo "    版が違います。入れ替えません（.amazon-linux-version と EC2 を作り直したときの版を確かめてください）"
  echo "DEPLOY_VERSION_MISMATCH"
  exit 1
fi

# 3. 取り出して、チェックサムを照らし合わせる -----------------------------------
log "3/8 アプリを取り出し、PC で組み立てたものと同じか確かめます"
aws s3api get-object --bucket "$BUCKET" --key "$API_KEY" --version-id "$api_ver" \
  "$WORK/api.tar.gz" --region "$REGION" > /dev/null
aws s3api get-object --bucket "$BUCKET" --key "$WEB_KEY" --version-id "$web_ver" \
  "$WORK/web.tar.gz" --region "$REGION" > /dev/null
if [ "$(sha256_b64 "$WORK/api.tar.gz")" != "$api_sha" ] || [ "$(sha256_b64 "$WORK/web.tar.gz")" != "$web_sha" ]; then
  echo "    チェックサムが一致しません。入れ替えません"
  exit 1
fi
mkdir "$WORK/api" "$WORK/web"
tar -xzf "$WORK/api.tar.gz" -C "$WORK/api"
tar -xzf "$WORK/web.tar.gz" -C "$WORK/web"
if [ ! -f "$WORK/api/config.ru" ] || [ ! -x "$WORK/api/bin-tools/mysqldump" ] || [ ! -f "$WORK/web/index.html" ]; then
  echo "    アプリのファイルが足りません（config.ru、bin-tools/mysqldump、index.html）。入れ替えません"
  exit 1
fi
echo "    一致しました"

# 4. 接続先を書く ---------------------------------------------------------------
# 秘密情報は書かない（Rails の起動の直前に run.sh がパラメータストアから読む）
log "4/8 Rails の接続先を書きます（秘密情報は書きません）"
ensure_rds_ca
cat > "$APP_ENV" <<EOF
RAILS_ENV=production
REGION=$REGION
DB_HOST=$DB_HOST
DB_NAME=$DB_NAME
DB_USERNAME=$DB_USER
DB_SSL_CA=$RDS_CA
DB_SSL_MODE=$DB_SSL_MODE
DB_PASSWORD_PARAM=$DB_PASSWORD_PARAM
SECRET_KEY_BASE_PARAM=$SECRET_KEY_BASE_PARAM
HOME=/tmp
EOF
chown root:booktracker "$APP_ENV"
chmod 640 "$APP_ENV"

# 5. Rails を入れ替える ---------------------------------------------------------
log "5/8 Rails を止めて、入れ替えます"
systemctl stop booktracker-api || true
rm -rf "$APP_DIR.old"
if [ -d "$APP_DIR" ]; then mv "$APP_DIR" "$APP_DIR.old"; fi
mv "$WORK/api" "$APP_DIR"
chown -R root:root "$APP_DIR"
chmod -R a+rX "$APP_DIR"
# Rails が書き込むのは tmp だけ（起動を速くするための控え。記録は標準出力に書く）
mkdir -p "$APP_DIR/tmp" "$APP_DIR/log"
chown -R booktracker:booktracker "$APP_DIR/tmp" "$APP_DIR/log"
rm -rf "$APP_DIR.old"

# 6. DB を新しい形にする（マイグレーション）と、ログインのユーザーを合わせる -------
# 作業の始め（RESTORE=1）は、その前に S3 のバックアップから書き戻す（restore.sh）。
# マイグレーションより先に戻す。先に表を作ると、「DB が空」の確認で書き戻せなくなるため
log "6/8 DB の形を新しくし、ログインのユーザーを合わせます"
prepare_db_client
if [ "${RESTORE:-0}" = "1" ]; then
  restore_from_backup
fi
if rails_task runner 'exit(ActiveRecord::Base.connection_pool.migration_context.needs_migration? ? 10 : 0)'; then
  echo "    DB の形は新しいままです"
else
  status=$?
  if [ "$status" -ne 10 ]; then echo "    DB の形を調べられませんでした"; exit 1; fi
  if [ "$(count_tables)" != "0" ]; then
    echo "    マイグレーションの前に、DB の写しを EC2 の中に取ります（$PRE_MIGRATE_DUMP）"
    mkdir -p "$(dirname "$PRE_MIGRATE_DUMP")"
    chmod 700 "$(dirname "$PRE_MIGRATE_DUMP")"
    "$MYSQLDUMP" --defaults-extra-file="$DB_CNF" --single-transaction --skip-masking-policies \
      --set-gtid-purged=OFF --no-tablespaces --hex-blob "$DB_NAME" | gzip > "$PRE_MIGRATE_DUMP.tmp"
    mv "$PRE_MIGRATE_DUMP.tmp" "$PRE_MIGRATE_DUMP"
  fi
  if ! rails_task db:migrate; then
    echo "    マイグレーションに失敗しました。Rails は止まったままです"
    if [ -f "$PRE_MIGRATE_DUMP" ]; then
      echo "    直前の写しは $PRE_MIGRATE_DUMP にあります（戻し方は infra/README.md）"
    fi
    exit 1
  fi
  echo "    DB の形を新しくしました"
fi
# ログインのユーザー。パスワードが変わっていれば書き換える（要件定義書 7.5）
# ID とパスワードが暗号化されていなければ、使わずに止める（2つとも調べてから止める）。
# ここで止めると Rails は止まったままになる。アプリのファイルより前で調べると、作った直後のサーバーに
# 退避の道具が無いままになり、stop.ps1 で消せなくなるので、ここで調べる
encrypted=1
require_secure_string "$OWNER_LOGIN_ID_PARAM" || encrypted=0
require_secure_string "$OWNER_PASSWORD_PARAM" || encrypted=0
[ "$encrypted" = "1" ] || exit 1
owner_id="$(read_parameter "$OWNER_LOGIN_ID_PARAM")" || { echo "    パラメータ $OWNER_LOGIN_ID_PARAM を読めません（ユーザーが入れる。infra/README.md）"; exit 1; }
owner_pw="$(read_parameter "$OWNER_PASSWORD_PARAM")" || { echo "    パラメータ $OWNER_PASSWORD_PARAM を読めません（ユーザーが入れる。infra/README.md）"; exit 1; }
OWNER_LOGIN_ID="$owner_id" OWNER_PASSWORD="$owner_pw" rails_task owner:setup | sed 's/^/    /'
unset owner_id owner_pw

# 7. Rails を起動し、応答するまで待つ ---------------------------------------------
log "7/8 Rails を起動し、応答するまで待ちます"
systemctl daemon-reload
systemctl start booktracker-api
started=$(date +%s)
until [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3000/api/health || true)" = "200" ]; do
  if [ $(( $(date +%s) - started )) -ge $START_TIMEOUT ]; then
    echo "    $START_TIMEOUT 秒たっても Rails が応答しません。記録の最後:"
    tail -n 40 /var/log/booktracker/rails.log || true
    systemctl status booktracker-api --no-pager || true
    exit 1
  fi
  sleep 3
done
echo "    応答しました（$(( $(date +%s) - started )) 秒）"

# 8. 画面を入れ替え、nginx を通して確かめる ---------------------------------------
# 画面は、別の場所に置いてから名前を付け替える（入れ替えの途中の、半端な状態を見せない）
log "8/8 画面を入れ替え、nginx を通して確かめます"
chmod -R a+rX "$WORK/web"
rm -rf "$WEB_DIR.new" "$WEB_DIR.old"
cp -r "$WORK/web" "$WEB_DIR.new"
if [ -d "$WEB_DIR" ]; then mv "$WEB_DIR" "$WEB_DIR.old"; fi
mv "$WEB_DIR.new" "$WEB_DIR"
rm -rf "$WEB_DIR.old"
systemctl reload nginx
page="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/)"
api="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/api/health)"
echo "    画面: HTTP $page、API: HTTP $api"
if [ "$page" != "200" ] || [ "$api" != "200" ]; then
  echo "    nginx を通すと応答しません"
  exit 1
fi
echo "    メモリ: $(free -m | awk '/^Mem:/ {print "使用 " $3 "MB / 全体 " $2 "MB"}')"

echo "DEPLOY_OK"
