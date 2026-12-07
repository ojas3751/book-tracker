# ユーザーごとの設定（要件定義書 3.8、5章）。表示の色はブラウザの localStorage に置くので、ここには持たない
class CreateSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :settings do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.boolean :show_missing_backlist, null: false, default: false

      t.timestamps
    end
  end
end
