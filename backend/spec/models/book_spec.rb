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
    it "ハイフンなしの 13 桁は保存できる" do
      expect(Book.new(title: "本", source: :rakuten, isbn: "9784088820002")).to be_valid
    end

    it "10 桁は 13 桁にして持つ（最後が X のものも）" do
      expect(create_book(isbn: "4088725093").reload.isbn).to eq "9784088725093"
      expect(create_book(isbn: "080442957X").reload.isbn).to eq "9780804429573"
    end

    it "10 桁で探しても、13 桁で持っている本が見つかる" do
      book = create_book(isbn: "9784088725093")
      expect(Book.find_by(isbn: "4088725093")).to eq book
    end

    it "同じ本を 10 桁と 13 桁で二重に作れない" do
      create_book(isbn: "9784088725093")
      expect(Book.new(title: "本", source: :rakuten, isbn: "4088725093")).not_to be_valid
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

  describe "判型（2.1）" do
    it "決まった値と、分からない（nil）は保存できる" do
      [ "tankobon", "bunko", "shinsho", "comic", nil ].each do |book_format|
        expect(Book.new(title: "本", source: :rakuten, book_format: book_format)).to be_valid
      end
    end

    it "決まっていない値は保存できない" do
      expect(Book.new(title: "本", source: :rakuten, book_format: "any")).not_to be_valid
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
