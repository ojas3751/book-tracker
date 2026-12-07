require "rails_helper"

RSpec.describe UserBook do
  let(:user) { create_user }
  let(:book) { create_book }

  def build(**attrs)
    UserBook.new({ user: user, book: book, purchase_status: :planned }.merge(attrs))
  end

  it "購入状況がなければ保存できない" do
    expect(build(purchase_status: nil)).not_to be_valid
  end

  it "同じ本を2回は登録できない" do
    create_user_book(user: user, book: book)
    expect(build).not_to be_valid
  end

  it "ほかのユーザーなら同じ本を登録できる（書誌データは共有。5章）" do
    create_user_book(user: create_user, book: book)
    expect(build).to be_valid
  end

  describe "購入済みのとき（3.1、3.2）" do
    let(:purchased) { { purchase_status: :purchased, read_status: :tsundoku, media_type: :paper, store_tag: store_tag(user) } }

    it "読書状態・媒体・購入場所がそろえば保存できる" do
      expect(build(**purchased)).to be_valid
    end

    it "読書状態・媒体・購入場所のどれかが欠けると保存できない" do
      %i[read_status media_type store_tag].each do |attr|
        expect(build(**purchased, attr => nil)).not_to be_valid, "#{attr} がなくても保存できた"
      end
    end

    it "購入場所は購入場所のタグでなければならない" do
      general = user.tags.create!(name: "お気に入り", kind: :general)
      expect(build(**purchased, store_tag: general)).not_to be_valid
    end

    it "ほかのユーザーの購入場所のタグは使えない" do
      expect(build(**purchased, store_tag: store_tag(create_user))).not_to be_valid
    end
  end

  describe "購入済みでないとき（5章）" do
    it "読書状態・媒体・購入場所は入れられない" do
      expect(build(read_status: :tsundoku)).not_to be_valid
      expect(build(media_type: :ebook)).not_to be_valid
      expect(build(store_tag: store_tag(user))).not_to be_valid
    end
  end

  describe "評価（3.2）" do
    it "1〜10 の整数なら保存できる" do
      expect(build(rating: 1)).to be_valid
      expect(build(rating: 10)).to be_valid
      expect(build(rating: nil)).to be_valid
    end

    it "範囲の外は保存できない" do
      expect(build(rating: 0)).not_to be_valid
      expect(build(rating: 11)).not_to be_valid
    end
  end

  it "決まっていない値は保存できない" do
    expect(build(purchase_status: "borrowed")).not_to be_valid
  end

  it "ほかのユーザーのシリーズには入れられない" do
    expect(build(series: create_series(user: create_user))).not_to be_valid
  end

  it "ほかのユーザーが手で入力した本は登録できない（3.1）" do
    manual = create_book(source: :manual, isbn: nil, owner_user: create_user)
    expect(build(book: manual)).not_to be_valid
  end

  it "消したら、付けていたタグのつながりも消える" do
    tag = user.tags.create!(name: "お気に入り", kind: :general)
    user_book = create_user_book(user: user, book: book)
    user_book.user_book_tags.create!(tag: tag)

    user_book.destroy!

    expect(UserBookTag.count).to eq 0
    expect(Tag.exists?(tag.id)).to be true
  end
end
