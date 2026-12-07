# シリーズ（要件定義書 3.5、5章）
class CreateSeries < ActiveRecord::Migration[8.1]
  def change
    create_table :series do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.string :name_kana
      t.string :search_keyword
      t.string :author_key
      t.string :preferred_format, null: false, default: "any"
      t.boolean :tracking, null: false, default: true
      t.datetime :last_checked_at

      t.timestamps
    end
  end
end
