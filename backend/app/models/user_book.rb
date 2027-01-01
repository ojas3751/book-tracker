# 本棚に登録した本と、そのステータス（要件定義書 3.2）
class UserBook < ApplicationRecord
  enum :purchase_status, %w[purchased planned skip].index_with(&:itself), prefix: true, validate: true
  enum :read_status, %w[tsundoku reading finished].index_with(&:itself), prefix: true, validate: { allow_nil: true }
  # 媒体。要件定義書 5章の format は Ruby の format メソッドとぶつかるので media_type にした
  enum :media_type, %w[paper ebook].index_with(&:itself), prefix: true, validate: { allow_nil: true }

  belongs_to :user
  belongs_to :book
  belongs_to :series, optional: true
  belongs_to :store_tag, class_name: "Tag", optional: true, inverse_of: :store_user_books
  has_many :user_book_tags, dependent: :delete_all
  has_many :tags, through: :user_book_tags

  validates :book_id, uniqueness: { scope: :user_id }
  # 上限は、桁あふれを入力の誤りとして返すため（DB の列の範囲を超えると、サーバーの不具合の扱いになる）
  validates :volume, numericality: { only_integer: true, in: 0..TitleVolume::MAX_VOLUME }, allow_nil: true
  # 星5つを 0.5 刻みで、1〜10 の整数にして持つ（星1つ＝2）
  validates :rating, numericality: { only_integer: true, in: 1..10 }, allow_nil: true

  # 読書状態・媒体・購入場所は購入済みのときだけ入れ、そのときは必須（3.1、3.2）
  with_options if: :purchase_status_purchased? do
    validates :read_status, :media_type, :store_tag, presence: true
  end
  with_options unless: :purchase_status_purchased? do
    validates :read_status, :media_type, :store_tag, absence: true
  end

  validate :series_belongs_to_user
  validate :store_tag_is_users_store_tag
  validate :manual_book_belongs_to_user

  private

  def series_belongs_to_user
    errors.add(:series, :invalid) if series && series.user_id != user_id
  end

  def store_tag_is_users_store_tag
    return unless store_tag

    errors.add(:store_tag, :invalid) unless store_tag.user_id == user_id && store_tag.kind_store?
  end

  # 手で入力した本は、入力した人だけが登録できる（3.1）
  def manual_book_belongs_to_user
    errors.add(:book, :invalid) if book&.source_manual? && book.owner_user_id != user_id
  end
end
