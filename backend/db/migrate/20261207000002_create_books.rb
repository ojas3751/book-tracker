# 書誌データ（要件定義書 5章）。API から取った本はユーザーの間で共有する。
# 手で入力した本（source が manual）だけは owner_user_id の人のものにする
class CreateBooks < ActiveRecord::Migration[8.1]
  def change
    create_table :books do |t|
      # ISBN のない本（手で入力した本）があるので null を許す。MySQL の一意の索引は null どうしを重複とみなさない
      t.string :isbn, limit: 13
      t.string :title, null: false
      t.string :sub_title
      t.string :series_name
      t.string :authors
      t.string :title_kana
      t.string :author_kana
      t.string :publisher
      # 楽天の salesDate そのまま（表示に使う）と、比べるための日付（3.7.6）
      t.string :sales_date_raw
      t.date :sales_date
      # 楽天の判型の番号（1＝単行本、2＝文庫、3＝新書 など。3.5）
      t.integer :size
      t.string :genre_id
      t.text :cover_url
      t.text :item_url
      t.string :source, null: false
      t.references :owner_user, foreign_key: { to_table: :users }

      t.timestamps
    end
    add_index :books, :isbn, unique: true
  end
end
