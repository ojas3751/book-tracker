# ログインのユーザー（要件定義書 7.5）。当面は固定のユーザーを1人だけ作る
class User < ApplicationRecord
  # 購入場所のタグの初期データ（3.3）。並び順もこの順にする
  INITIAL_STORE_TAG_NAMES = %w[Kindle 楽天 Google その他].freeze

  # パスワードの決まり（要件定義書 7.5）。使える文字は絞らない。
  # 長い方の上限は bcrypt の72バイト（has_secure_password が確かめる。日本語なら24文字ほど）
  PASSWORD_MIN_LENGTH = 12

  # パスワードは元に戻せない形（bcrypt）で password_digest に保存する
  has_secure_password
  has_many :sessions, dependent: :destroy

  # 退会のときにすべての登録データを消せるようにしておく（6.2）。
  # 手で入力した本（owned_books）は、本棚の登録（user_books）を消したあとに消す必要があるので最後に書く
  has_many :user_books, dependent: :destroy
  has_many :release_candidates, dependent: :destroy
  has_many :series, dependent: :destroy
  has_many :tags, dependent: :destroy
  has_one :setting, dependent: :destroy
  has_many :owned_books, class_name: "Book", foreign_key: :owner_user_id, inverse_of: :owner_user, dependent: :destroy

  validates :login_id, presence: true, uniqueness: true, length: { maximum: 255 }
  # パスワードを変えないときの保存（password が nil）では確かめない
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true

  after_create :create_initial_data

  private

  def create_initial_data
    create_setting!
    INITIAL_STORE_TAG_NAMES.each_with_index do |name, i|
      tags.create!(name: name, kind: :store, sort_order: i)
    end
  end
end
