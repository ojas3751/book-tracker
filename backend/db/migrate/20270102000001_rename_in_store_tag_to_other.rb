# 購入場所の初期データ「店頭」を「その他」に変え、初期データの中の最後に移す（要件定義書 3.3）。
# 初期データ（User::INITIAL_STORE_TAG_NAMES）を変えても作成済みのタグは変わらないので、ここで直す。
# タグの番号は変わらないので、付いている本の購入場所はそのまま。
# タグを足す画面はまだ無く、持っている購入場所は初期データだけなので、並びの最後に移せばよい。
# （「その他」を自分で作ったユーザーがいれば一意の制約で止まるが、同じ理由でいない）
class RenameInStoreTagToOther < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE tags
      JOIN (SELECT user_id, MAX(sort_order) AS max_order FROM tags WHERE kind = 'store' GROUP BY user_id) AS stores
        ON stores.user_id = tags.user_id
      SET tags.name = 'その他', tags.sort_order = stores.max_order + 1, tags.updated_at = UTC_TIMESTAMP(6)
      WHERE tags.kind = 'store' AND tags.name = '店頭'
    SQL
  end

  # 元の初期データでは先頭（0）だった
  def down
    execute <<~SQL
      UPDATE tags
      SET name = '店頭', sort_order = 0, updated_at = UTC_TIMESTAMP(6)
      WHERE kind = 'store' AND name = 'その他'
    SQL
  end
end
