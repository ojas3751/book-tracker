# タグ（要件定義書 3.3）。購入場所のタグ（store）と自由なタグ（general）を同じ表で持つ
class Tag < ApplicationRecord
  enum :kind, %w[store general].index_with(&:itself), prefix: true, validate: true

  belongs_to :user
  # タグを消したら、付いていた本から外す。購入場所のタグなら、その本の購入場所が空になる（3.3）
  has_many :user_book_tags, dependent: :delete_all
  has_many :store_user_books, class_name: "UserBook", foreign_key: :store_tag_id,
                              inverse_of: :store_tag, dependent: :nullify

  normalizes :name, with: ->(name) { name.strip }

  # 同じ種類の中では同じ名前を作れない（3.3）。大文字と小文字などの扱いは列の照合順序に従う（マイグレーションを参照）
  validates :name, presence: true, length: { maximum: 255 }, uniqueness: { scope: [ :user_id, :kind ] }
  validates :sort_order, numericality: { only_integer: true }
end
