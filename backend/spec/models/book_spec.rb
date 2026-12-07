require "rails_helper"

RSpec.describe Book do
  let(:user) { create_user }

  it "タイトルがなければ保存できない" do
    expect(Book.new(title: "", source: :rakuten)).not_to be_valid
  end

  it "決まっていない取得元は保存できない" do
    expect(Book.new(title: "本", source: "amazon")).not_to be_valid
  end

  describe "ISBN" do
    it "ハイフンなしの 13 桁と、最後が X の 10 桁は保存できる" do
      expect(Book.new(title: "本", source: :rakuten, isbn: "9784088820002")).to be_valid
      expect(Book.new(title: "本", source: :rakuten, isbn: "408882000X")).to be_valid
    end

    it "ハイフン付きや桁の違うものは保存できない" do
      expect(Book.new(title: "本", source: :rakuten, isbn: "978-4088820002")).not_to be_valid
      expect(Book.new(title: "本", source: :rakuten, isbn: "12345")).not_to be_valid
    end

    it "同じ ISBN の本は作れない（3.1）" do
      create_book(isbn: "9784088820002")
      expect(Book.new(title: "本", source: :manual, owner_user: user, isbn: "9784088820002")).not_to be_valid
    end

    it "ISBN のない本は何冊でも作れる" do
      create_book(source: :manual, owner_user: user, isbn: nil)
      expect { create_book(source: :manual, owner_user: user, isbn: nil) }.not_to raise_error
    end
  end

  describe "手で入力した本の持ち主（5章）" do
    it "手で入力した本は、持ち主がなければ保存できない" do
      expect(Book.new(title: "本", source: :manual)).not_to be_valid
    end

    it "API から取った本は、持ち主を持てない" do
      expect(Book.new(title: "本", source: :rakuten, owner_user: user)).not_to be_valid
    end
  end

  it "本棚に登録されている本は消せない" do
    book = create_book
    create_user_book(user: user, book: book)
    expect(book.destroy).to be false
    expect(Book.exists?(book.id)).to be true
  end
end
