# テストで使うデータを作る補助。必須の項目に決まった値を入れ、テストごとに変えたい項目だけ引数で渡す
module RecordHelpers
  TEST_PASSWORD = "test-password-123".freeze

  def create_user(login_id: "user-#{SecureRandom.hex(4)}", password: TEST_PASSWORD)
    User.create!(login_id: login_id, password: password)
  end

  def create_book(**attrs)
    Book.create!({ title: "テストの本", source: :rakuten, isbn: "978#{rand(10**10).to_s.rjust(10, '0')}" }.merge(attrs))
  end

  def create_series(user:, **attrs)
    Series.create!({ user: user, name: "テストのシリーズ" }.merge(attrs))
  end

  def store_tag(user, name = "その他")
    user.tags.kind_store.find_by!(name: name)
  end

  def create_user_book(user:, book: create_book, **attrs)
    UserBook.create!({ user: user, book: book, purchase_status: :planned }.merge(attrs))
  end
end

RSpec.configure do |config|
  config.include RecordHelpers
end
