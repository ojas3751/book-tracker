# shellcheck shell=bash
# =============================================================================
# 復元：S3 のバックアップを RDS に書き戻す（EC2 の中で実行される）
# =============================================================================
#
# ここには関数だけを書く。作業の始め（start.ps1）のとき、PC のスクリプトが
# common.sh・このファイル・deploy.sh の順につなげて送り、deploy.sh が、アプリのファイルを置いた後、
# マイグレーションと Rails の起動の前に restore_from_backup を呼ぶ。
# 書き戻しに使う mysql はアプリと一緒に運ぶので、アプリのファイルを置く前には呼べない。
#
# 結果は「RESTORE_RESULT <結果>」の行で PC 側に伝える:
#   ok                 書き戻して、件数も一致した
#   no_backup          バックアップがまだ無い（初めて）。空の DB のまま始める
#   skipped_not_empty  DB に表が既にある。重ねて書き戻さない
#   （失敗したら、作りかけの表を消して、終了する）
#
# 守っていること:
#   ・DB に表が1つでもあれば、何もしない（既にあるデータを壊さない）
#   ・取り出したファイルを、退避したときのチェックサムと照らし合わせてから書き戻す
#   ・書き戻した後、表ごとの件数を、退避したときの件数と照らし合わせる
#   ・途中で失敗したら、作りかけの表を消して空に戻す。MySQL は表の作成を取り消せない（トランザクションに入らない）ので、
#     自分で消す。消してよいのは、書き戻す前に「表が1つも無い」ことを確かめているから

# 書き戻しが途中で失敗したときに、作った表をすべて消す
drop_all_tables() {
  local tables t
  tables="$(sql "SELECT table_name FROM information_schema.tables WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE'")"
  for t in $tables; do
    sql "SET FOREIGN_KEY_CHECKS = 0; DROP TABLE \`$t\`"
  done
}

restore_from_backup() {
  log "    復元 1/5 DB が空か確かめます"
  local tables
  tables="$(count_tables)"
  if [ "$tables" != "0" ]; then
    echo "    DB に表が既に $tables 個あります: $(count_rows_json)"
    echo "    既にあるデータを壊さないよう、書き戻しません"
    echo "RESTORE_RESULT skipped_not_empty"
    return 0
  fi

  log "    復元 2/5 バックアップがあるか確かめます"
  if ! s3_exists "$MANIFEST_KEY"; then
    echo "    バックアップはまだありません。空の DB のまま始めます"
    echo "RESTORE_RESULT no_backup"
    return 0
  fi
  aws s3 cp "s3://$BUCKET/$MANIFEST_KEY" "$WORK/backup.json" --region "$REGION" --only-show-errors
  local version_id expected_checksum created_at
  read -r version_id expected_checksum created_at < <(python3 - "$WORK/backup.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
print(m["dump_version_id"], m["sha256_b64"], m["created_at"])
PY
)
  echo "    退避した日時（世界標準時）: $created_at"

  log "    復元 3/5 バックアップを取り出し、中身が退避したときと同じか確かめます"
  aws s3api get-object --bucket "$BUCKET" --key "$DUMP_KEY" --version-id "$version_id" \
    --checksum-mode ENABLED "$WORK/backup.sql.gz" --region "$REGION" > /dev/null
  if [ "$(sha256_b64 "$WORK/backup.sql.gz")" != "$expected_checksum" ]; then
    echo "    チェックサムが一致しません。書き戻しません"
    exit 1
  fi
  gzip -t "$WORK/backup.sql.gz"
  echo "    一致しました"

  # 書き戻す。失敗したら（途中で止まったら）作りかけの表を消す
  log "    復元 4/5 DB に書き戻します"
  if ! gunzip -c "$WORK/backup.sql.gz" | "$MYSQL" --defaults-extra-file="$DB_CNF" "$DB_NAME"; then
    echo "    書き戻しに失敗しました。作りかけの表を消して、空に戻します"
    drop_all_tables
    exit 1
  fi

  log "    復元 5/5 表ごとの件数を、退避したときと照らし合わせます"
  local restored
  restored="$(count_rows_json)"
  if ! RESTORED="$restored" python3 - "$WORK/backup.json" <<'PY'
import json, os, sys
expected = json.load(open(sys.argv[1]))["counts"]
actual = json.loads(os.environ["RESTORED"])
print("    退避したとき: " + json.dumps(expected, ensure_ascii=False))
print("    書き戻した後: " + json.dumps(actual, ensure_ascii=False))
if expected != actual:
    print("    件数が一致しません")
    sys.exit(1)
PY
  then
    echo "    件数が合わないので、書き戻した表を消して、空に戻します"
    drop_all_tables
    exit 1
  fi

  echo "RESTORE_RESULT ok"
}
