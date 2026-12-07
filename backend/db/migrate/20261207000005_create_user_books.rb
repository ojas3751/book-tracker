# 本棚に登録した本（要件定義書 3.2、5章）。登録した日は created_at を使う
class CreateUserBooks < ActiveRecord::Migration[8.1]
  def change
    create_table :user_books do |t|
      t.references :user, null: false, foreign_key: true
      # 本を消すときは先に登録を消す（3.9）。登録が残っている本は消せないようにする
      t.references :book, null: false, foreign_key: true
      # シリーズだけを消したときは「シリーズなし」に戻す（3.9）
      t.references :series, foreign_key: { on_delete: :nullify }
      t.integer :volume
      # read_status・media_type・store_tag_id は購入済みのときだけ入れる（5章）
      t.string :read_status
      t.string :purchase_status, null: false
      # 媒体（paper／ebook）。format は Ruby の format メソッドとぶつかるので media_type にした
      t.string :media_type
      # 購入場所のタグを消したら、その本の購入場所は空になる（3.3）
      t.references :store_tag, foreign_key: { to_table: :tags, on_delete: :nullify }
      # 1〜10（星1つ＝2）。未評価は null（3.2）
      t.integer :rating
      t.text :memo

      t.timestamps

      # 索引はテーブルの中で作る。外に書くと、戻すときに外部キーが使っている索引を先に消そうとして MySQL に止められる
      t.index [ :user_id, :book_id ], unique: true
    end
  end
end
