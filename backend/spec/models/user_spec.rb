require "rails_helper"

RSpec.describe User do
  describe "入力チェック" do
    it "ログインの ID がなければ保存できない" do
      expect(User.new(login_id: "")).not_to be_valid
    end

    it "同じログインの ID は作れない" do
      create_user(login_id: "owner")
      expect(User.new(login_id: "owner", password: RecordHelpers::TEST_PASSWORD)).not_to be_valid
    end

    it "パスワードがなければ保存できない" do
      expect(User.new(login_id: "owner")).not_to be_valid
    end

    it "パスワードは12文字以上（7.5）" do
      expect(User.new(login_id: "owner", password: "a" * 11)).not_to be_valid
      expect(User.new(login_id: "owner", password: "a" * 12)).to be_valid
    end

    it "パスワードに使える文字は絞らない（記号、空白、日本語）" do
      expect(User.new(login_id: "owner", password: "pass word!#%&'\"<>")).to be_valid
      expect(User.new(login_id: "owner", password: "にほんごのぱすわーどです")).to be_valid
    end

    it "パスワードは72バイトまで（bcrypt の上限）" do
      expect(User.new(login_id: "owner", password: "a" * 73)).not_to be_valid
    end

    it "パスワードを変えずに保存するときは、パスワードを確かめない" do
      user = User.find(create_user.id)
      expect(user.update(login_id: "renamed")).to be true
    end
  end

  describe "パスワード" do
    it "元に戻せない形で保存する" do
      user = create_user
      expect(user.password_digest).not_to include(RecordHelpers::TEST_PASSWORD)
      expect(User.authenticate_by(login_id: user.login_id, password: RecordHelpers::TEST_PASSWORD)).to eq user
    end
  end

  describe "作ったとき" do
    it "購入場所のタグの初期データを、決まった順で作る（3.3）" do
      user = create_user
      expect(user.tags.kind_store.order(:sort_order).pluck(:name)).to eq %w[Kindle 楽天 Google その他]
    end

    it "設定を既定の値で作る（3.8）" do
      user = create_user
      expect(user.setting.show_missing_backlist).to be false
    end
  end

  describe "削除したとき（退会。6.2）" do
    it "登録データをすべて消し、ほかの人と共有している書誌データは残す" do
      user = create_user
      shared = create_book
      manual = create_book(source: :manual, isbn: nil, owner_user: user)
      series = create_series(user: user)
      tag = user.tags.create!(name: "お気に入り", kind: :general)
      user_book = create_user_book(user: user, book: shared, series: series)
      user_book.user_book_tags.create!(tag: tag)
      create_user_book(user: user, book: manual)
      candidate_book = create_book
      ReleaseCandidate.create!(user: user, series: series, book: candidate_book, found_at: Time.current, category: :new)
      user.sessions.create!

      user.destroy!

      expect(Book.exists?(shared.id)).to be true
      expect(Book.exists?(candidate_book.id)).to be true
      expect(Book.exists?(manual.id)).to be false
      [ UserBook, UserBookTag, Series, Tag, ReleaseCandidate, Setting, Session ].each do |model|
        expect(model.count).to eq(0), "#{model.name} が残っている"
      end
    end
  end
end
