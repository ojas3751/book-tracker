# タグ（要件定義書 3.3、5章）。購入場所のタグ（store）と自由なタグ（general）を kind で分ける
class CreateTags < ActiveRecord::Migration[8.1]
  def change
    create_table :tags do |t|
      t.references :user, null: false, foreign_key: true
      # 既定の照合順序（utf8mb4_0900_ai_ci）では「は」と「ば」が同じになり、別のタグが作れなくなる。
      # 濁点・半濁点は区別し、大文字と小文字・全角と半角・ひらがなとカタカナは同じ名前とみなす照合順序にする
      t.string :name, null: false, collation: "utf8mb4_0900_as_ci"
      t.string :kind, null: false
      t.integer :sort_order, null: false, default: 0

      t.timestamps
    end
    # 同じ種類の中では同じ名前を作れない（3.3）
    add_index :tags, [ :user_id, :kind, :name ], unique: true
  end
end
