require "rails_helper"

RSpec.describe UserBookTag do
  let(:user) { create_user }
  let(:user_book) { create_user_book(user: user) }
  let(:tag) { user.tags.create!(name: "お気に入り", kind: :general) }

  it "自由なタグを付けられる" do
    expect(user_book.user_book_tags.new(tag: tag)).to be_valid
  end

  it "同じタグを2回は付けられない" do
    user_book.user_book_tags.create!(tag: tag)
    expect(user_book.user_book_tags.new(tag: tag)).not_to be_valid
  end

  it "購入場所のタグは付けられない（購入場所は user_books.store_tag_id で持つ）" do
    expect(user_book.user_book_tags.new(tag: store_tag(user))).not_to be_valid
  end

  it "ほかのユーザーのタグは付けられない" do
    other_tag = create_user.tags.create!(name: "お気に入り", kind: :general)
    expect(user_book.user_book_tags.new(tag: other_tag)).not_to be_valid
  end
end
