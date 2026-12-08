# ログインのパスワード（要件定義書 7.5）。元に戻せない形（bcrypt）で保存する
class AddPasswordDigestToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :password_digest, :string, null: false
  end
end
