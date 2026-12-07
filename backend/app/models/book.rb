# 書誌データ（要件定義書 5章）。API から取った本はユーザーの間で共有する。
# 手で入力した本（source が manual）だけは、入力した人（owner_user）のものにする
class Book < ApplicationRecord
  enum :source, %w[rakuten google openbd ndl manual].index_with(&:itself), prefix: true, validate: true

  belongs_to :owner_user, class_name: "User", optional: true, inverse_of: :owned_books
  # 本棚に登録されている本や、新刊候補になっている本は消せない（外部キーで止める）
  has_many :user_books, dependent: :restrict_with_error
  has_many :release_candidates, dependent: :restrict_with_error

  # ISBN はハイフンなしの 10 桁か 13 桁（10 桁の最後は X のことがある）
  validates :isbn, format: { with: /\A(\d{9}[\dX]|\d{13})\z/ }, uniqueness: true, allow_nil: true
  validates :title, presence: true
  validates :title, :sub_title, :series_name, :authors, :title_kana, :author_kana,
            :publisher, :sales_date_raw, :genre_id, length: { maximum: 255 }
  validates :size, numericality: { only_integer: true }, allow_nil: true
  validates :owner_user, presence: true, if: :source_manual?
  validates :owner_user, absence: true, unless: :source_manual?
end
