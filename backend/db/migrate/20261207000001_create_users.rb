# ログインのユーザー（要件定義書 7.5）。ユーザー登録は作らず、固定のユーザーを1人だけ作る。
# パスワードの保存とログインの記録（sessions）は M1-3 で足す
class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :login_id, null: false

      t.timestamps
    end
    add_index :users, :login_id, unique: true
  end
end
