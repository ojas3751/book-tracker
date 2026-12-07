# シリーズ（要件定義書 3.5）
class Series < ApplicationRecord
  # any（どの判型でも追う）、tankobon（単行本）、bunko（文庫）、shinsho（新書）、comic（漫画）
  enum :preferred_format, %w[any tankobon bunko shinsho comic].index_with(&:itself), prefix: true, validate: true

  belongs_to :user
  # シリーズだけを消したときは、本を「シリーズなし」に戻す。候補は消す（3.9）
  has_many :user_books, dependent: :nullify
  has_many :release_candidates, dependent: :delete_all

  validates :name, presence: true
  validates :name, :name_kana, :search_keyword, :author_key, length: { maximum: 255 }
  validates :tracking, inclusion: { in: [ true, false ] }
end
