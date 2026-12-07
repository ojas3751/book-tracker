# ユーザーごとの設定（要件定義書 3.8）。ユーザーを作るときに一緒に作る
class Setting < ApplicationRecord
  belongs_to :user

  validates :user_id, uniqueness: true
  validates :show_missing_backlist, inclusion: { in: [ true, false ] }
end
