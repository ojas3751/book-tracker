# 新刊候補（要件定義書 3.7）
class ReleaseCandidate < ApplicationRecord
  # new（新刊・予約）、backlist（未所持の既刊）、variant（別版）（3.7.4）
  enum :category, %w[new backlist variant].index_with(&:itself), prefix: true, validate: true
  # new（未判定）、added（本棚に追加した）、dismissed（対象外にした）（3.7.7）
  enum :state, %w[new added dismissed].index_with(&:itself), prefix: true, validate: true
  # 対象外にした理由。comicalize（コミカライズ）、other（別作品）、variant（別版）。選ばなくてもよい（3.7.7）
  enum :dismiss_reason, %w[comicalize other variant].index_with(&:itself), prefix: true, validate: { allow_nil: true }

  belongs_to :user
  belongs_to :series
  belongs_to :book

  # 同じ本を二重に記録しない（3.7.3）
  validates :book_id, uniqueness: { scope: :user_id }
  validates :found_at, presence: true
  validates :volume, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :dismissed_at, presence: true, if: :state_dismissed?
  validates :dismiss_reason, :dismissed_at, absence: true, unless: :state_dismissed?

  validate :series_belongs_to_user
  validate :book_has_isbn

  private

  def series_belongs_to_user
    errors.add(:series, :invalid) if series && series.user_id != user_id
  end

  # 新刊候補は API から取るので、必ず ISBN がある（5章）
  def book_has_isbn
    errors.add(:book, :invalid) if book && book.isbn.blank?
  end
end
