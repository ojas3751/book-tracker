require "rails_helper"

RSpec.describe Tag do
  let(:user) { create_user }

  it "名前の前後の空白は取り除く" do
    tag = user.tags.create!(name: "  お気に入り ", kind: :general)
    expect(tag.name).to eq "お気に入り"
  end

  it "名前がなければ保存できない" do
    expect(user.tags.new(name: " ", kind: :general)).not_to be_valid
  end

  describe "同じ名前（3.3）" do
    it "同じ種類の中では作れない" do
      expect(user.tags.new(name: "その他", kind: :store)).not_to be_valid
    end

    it "種類が違えば作れる" do
      expect(user.tags.new(name: "その他", kind: :general)).to be_valid
    end

    it "ほかのユーザーなら作れる" do
      other = create_user
      expect(other.tags.kind_store.where(name: "その他")).to exist
    end

    it "大文字と小文字、全角と半角、ひらがなとカタカナの違いだけなら同じ名前とみなす" do
      expect(user.tags.new(name: "kindle", kind: :store)).not_to be_valid
      expect(user.tags.new(name: "Ｋｉｎｄｌｅ", kind: :store)).not_to be_valid
      user.tags.create!(name: "まんが", kind: :general)
      expect(user.tags.new(name: "マンガ", kind: :general)).not_to be_valid
    end

    it "濁点の有無が違えば別の名前とみなす" do
      user.tags.create!(name: "ハード", kind: :general)
      expect(user.tags.new(name: "バード", kind: :general)).to be_valid
    end

    it "入力チェックをすり抜けても、データベースの一意の制約で止まる" do
      dup = user.tags.new(name: "kindle", kind: :store)
      expect { dup.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "消したとき（3.3）" do
    it "付いていた本から外れる" do
      tag = user.tags.create!(name: "お気に入り", kind: :general)
      user_book = create_user_book(user: user)
      user_book.user_book_tags.create!(tag: tag)

      tag.destroy!

      expect(user_book.reload.tags).to be_empty
    end

    it "購入場所のタグなら、その本の購入場所が空になる" do
      tag = store_tag(user)
      user_book = create_user_book(user: user, purchase_status: :purchased, read_status: :tsundoku,
                                   media_type: :paper, store_tag: tag)

      tag.destroy!

      expect(user_book.reload.store_tag).to be_nil
    end
  end
end
