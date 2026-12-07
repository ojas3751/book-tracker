# 本に付けたタグ（要件定義書 3.3、5章）。本棚の登録（user_books）とタグをつなぐ。
# どちらかを消したら、つながりも消す（タグを消したら、付いていた本から外す）
class CreateUserBookTags < ActiveRecord::Migration[8.1]
  def change
    create_table :user_book_tags do |t|
      t.references :user_book, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :tag, null: false, foreign_key: { on_delete: :cascade }

      t.timestamps

      # 索引はテーブルの中で作る（戻すときに、外部キーが使っている索引を先に消さないため）
      t.index [ :user_book_id, :tag_id ], unique: true
    end
  end
end
