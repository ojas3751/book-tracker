# 本に付けた自由なタグ（要件定義書 3.3）。購入場所のタグは user_books.store_tag_id で持つので、ここには入れない
class UserBookTag < ApplicationRecord
  belongs_to :user_book
  belongs_to :tag

  validates :tag_id, uniqueness: { scope: :user_book_id }
  validate :tag_is_users_general_tag

  private

  def tag_is_users_general_tag
    return unless tag && user_book

    errors.add(:tag, :invalid) unless tag.user_id == user_book.user_id && tag.kind_general?
  end
end
