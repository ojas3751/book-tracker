# 書誌データ（要件定義書 5章）。API から取った本はユーザーの間で共有する。
# 手で入力した本（source が manual）だけは、入力した人（owner_user）のものにする
class Book < ApplicationRecord
  enum :source, %w[rakuten google openbd ndl manual].index_with(&:itself), prefix: true, validate: true

  belongs_to :owner_user, class_name: "User", optional: true, inverse_of: :owned_books
  # 本棚に登録されている本や、新刊候補になっている本は消せない（外部キーで止める）
  has_many :user_books, dependent: :restrict_with_error
  has_many :release_candidates, dependent: :restrict_with_error

  # 判型。nil は分からない（取得先が返さないことがある）
  enum :book_format, %w[tankobon bunko shinsho comic].index_with(&:itself), prefix: true, validate: { allow_nil: true }

  # そのユーザーが使える書誌データ（共有の本と、自分が手で入力した本）
  scope :visible_to, ->(user) { where(owner_user_id: [ nil, user.id ]) }

  # ISBN はハイフンなしの 13 桁で持つ。10 桁は保存の前と、ISBN で探すときに 13 桁にする
  normalizes :isbn, with: ->(isbn) { Isbn.to13(isbn) }

  validates :isbn, format: { with: /\A\d{13}\z/ }, uniqueness: true, allow_nil: true
  validates :title, presence: true
  validates :title, :sub_title, :series_name, :authors, :title_kana, :author_kana,
            :publisher, :sales_date_raw, length: { maximum: 255 }
  validates :owner_user, presence: true, if: :source_manual?
  validates :owner_user, absence: true, unless: :source_manual?
end
