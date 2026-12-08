# ログインの状態（要件定義書 7.5）。ブラウザには、この行の id を署名付きの Cookie で持たせる。
# Rails 標準の認証の雛形は IP アドレスとブラウザの種類も残すが、アクセスの記録にあたるので持たない（6.2）
class CreateSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :sessions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
  end
end
