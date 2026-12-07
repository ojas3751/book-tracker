# ログインのユーザー（要件定義書 7.5）。当面は固定のユーザーを1人だけ作る
class User < ApplicationRecord
  # 購入場所のタグの初期データ（3.3）。並び順もこの順にする
  INITIAL_STORE_TAG_NAMES = %w[店頭 Kindle 楽天 Google].freeze

  # 退会のときにすべての登録データを消せるようにしておく（6.2）。
  # 手で入力した本（owned_books）は、本棚の登録（user_books）を消したあとに消す必要があるので最後に書く
  has_many :user_books, dependent: :destroy
  has_many :release_candidates, dependent: :destroy
  has_many :series, dependent: :destroy
  has_many :tags, dependent: :destroy
  has_one :setting, dependent: :destroy
  has_many :owned_books, class_name: "Book", foreign_key: :owner_user_id, inverse_of: :owner_user, dependent: :destroy

  validates :login_id, presence: true, uniqueness: true, length: { maximum: 255 }

  after_create :create_initial_data

  private

  def create_initial_data
    create_setting!
    INITIAL_STORE_TAG_NAMES.each_with_index do |name, i|
      tags.create!(name: name, kind: :store, sort_order: i)
    end
  end
end
