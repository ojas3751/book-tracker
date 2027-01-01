require "swagger_helper"

# 本棚への登録（要件定義書 3.1）。テストは偽の取得先を使う
RSpec.describe "User book API", type: :request do
  let(:user) { create_user }
  let(:isbn) { "9789999000035" }

  before { BookSearch::CACHE.clear }

  path "/api/user_books" do
    post "本棚に登録する" do
      tags "registration"
      consumes "application/json"
      produces "application/json"
      description "画面からは ISBN と入力した値だけを受け取り、書誌情報は取得先の応答から入れる。" \
                  "series_id（既存のシリーズ）と new_series_name（新規に作る）はどちらか一方か、どちらも null（なし）。" \
                  "新刊候補にある本は、候補を「本棚に追加した」にする"
      parameter name: :input, in: :body, schema: { "$ref" => "#/components/schemas/UserBookInput" }

      let(:input) { { isbn: isbn, new_series_name: "星降る図書室", volume: 3, purchase_status: "planned" } }

      response "201", "登録した" do
        schema "$ref" => "#/components/schemas/UserBookCreated"
        before { sign_in(user) }

        run_test! do |response|
          user_book = user.user_books.find(response.parsed_body["user_book_id"])
          expect(response.parsed_body["series_id"]).to eq user_book.series_id
          expect(user_book).to have_attributes(volume: 3, purchase_status: "planned", read_status: nil)
        end
      end

      response "400", "項目が足りないか、型が違う（RQ-01）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:input) { { isbn: isbn } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-01"
        end
      end

      response "401", "ログインしていない（AU-01）" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-01"
        end
      end

      response "403", "別のサイトからの送信（AU-03）", origin: "http://evil.example" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-03"
          expect(UserBook.count).to eq 0
        end
      end

      response "404", "取得先に本が無い、自分のシリーズではない（RQ-02）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:input) { { isbn: isbn, series_id: create_series(user: create_user).id, purchase_status: "planned" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-02"
          expect([ UserBook.count, Book.count ]).to eq [ 0, 0 ]
        end
      end

      response "409", "登録済み（RQ-04）" do
        schema "$ref" => "#/components/schemas/Error"
        before do
          sign_in(user)
          create_user_book(user: user, book: create_book(isbn: isbn))
        end

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-04"
          expect(user.series.count).to eq 0
        end
      end

      response "422", "入力の誤り（RQ-03）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:input) { { isbn: isbn, purchase_status: "purchased" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-03"
        end
      end

      response "502", "取得先から取れない（EX-01）" do
        schema "$ref" => "#/components/schemas/Error"
        before do
          sign_in(user)
          allow_any_instance_of(BookSources::Fake).to receive(:search).and_raise(BookSources::RequestFailed)
        end

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "EX-01"
        end
      end
    end
  end

  describe "登録の中身" do
    before { sign_in(user) }

    def register(**attrs)
      post "/api/user_books", params: { isbn: isbn, purchase_status: "planned" }.merge(attrs), as: :json
    end

    def code
      response.parsed_body.dig("error", "code")
    end

    it "書誌情報は取得先から入れ、新規のシリーズは最初の1冊から作る" do
      register(new_series_name: " 星降る図書室（紙） ", volume: 3)

      expect(response).to have_http_status(:created)
      expect(Book.sole).to have_attributes(isbn: isbn, title: "星降る図書室 3", authors: "架空 花子", source: "ndl",
                                           sales_date: Date.new(2026, 4, 3))
      expect(user.series.sole).to have_attributes(
        name: "星降る図書室（紙）", search_keyword: "星降る図書室", author_key: "架空 花子",
        preferred_format: "comic", tracking: true
      )
    end

    it "巻数を打ち替えても、検索キーワードはタイトルから作る" do
      register(new_series_name: "星降る図書室", volume: 5)

      expect(user.series.sole.search_keyword).to eq "星降る図書室"
    end

    it "ほかの人が手で入力した本は使わない" do
      create_book(isbn: isbn, source: :manual, owner_user: create_user, title: "他人が入力した題名")

      register
      expect(code).to eq "RQ-03"

      get "/api/registration_draft", params: { isbn: isbn }
      expect(response.parsed_body["book"]["title"]).to eq "星降る図書室 3"
    end

    it "シリーズなしは、巻数を持たない" do
      register(volume: 3)

      expect(user.user_books.sole).to have_attributes(series_id: nil, volume: nil)
      expect(user.series.count).to eq 0
    end

    it "既存のシリーズは、入力欄で変えた設定だけを保存する" do
      series = create_series(user: user, name: "手で直した名前", search_keyword: "手で直した語")

      register(series_id: series.id, volume: 3, tracking: false)

      expect(series.reload).to have_attributes(name: "手で直した名前", search_keyword: "手で直した語",
                                               tracking: false, preferred_format: "any")
    end

    it "共有の書誌データが既にあれば、取得先を呼ばずにそれを使う" do
      create_book(isbn: isbn, title: "先にある本")
      allow_any_instance_of(BookSources::Fake).to receive(:search).and_raise(BookSources::RequestFailed)

      register

      expect(response).to have_http_status(:created)
      expect(Book.sole.title).to eq "先にある本"
    end

    it "購入済みは、読書状態、媒体、購入場所、自由なタグを入れられる" do
      tag = user.tags.create!(name: "お気に入り", kind: :general)

      register(purchase_status: "purchased", read_status: "tsundoku", media_type: "paper",
               store_tag_id: store_tag(user).id, tag_ids: [ tag.id, tag.id ])

      user_book = user.user_books.sole
      expect(user_book).to have_attributes(read_status: "tsundoku", media_type: "paper", store_tag: store_tag(user))
      expect(user_book.tags).to eq [ tag ]
    end

    it "ほかの人のタグや、種類の違うタグは断り、何も残さない" do
      other = create_user
      [
        { tag_ids: [ other.tags.create!(name: "他人の", kind: :general).id ] },
        { tag_ids: [ store_tag(user).id ] },
        { tag_ids: [ 10**30 ] },
        { purchase_status: "purchased", read_status: "tsundoku", media_type: "paper",
          store_tag_id: store_tag(other).id },
        # 購入済みでないのに、無い購入場所
        { store_tag_id: 999_999 }
      ].each do |attrs|
        register(new_series_name: "星降る図書室", **attrs)
        expect(code).to eq("RQ-03"), "#{attrs}: #{code}"
      end

      expect([ UserBook.count, Book.count, user.series.count ]).to eq [ 0, 0, 0 ]
    end

    it "入力の誤りは、サーバーの不具合にしない" do
      {
        { volume: 10**12, new_series_name: "架空" } => "RQ-03",
        { volume: -1, new_series_name: "架空" } => "RQ-03",
        { new_series_name: "  " } => "RQ-03",
        { new_series_name: "架" * 256 } => "RQ-03",
        { new_series_name: "架空", preferred_format: "magazine" } => "RQ-03",
        { purchase_status: "borrowed" } => "RQ-03",
        { read_status: "finished" } => "RQ-03",
        { series_id: 1, new_series_name: "架空" } => "RQ-03",
        { series_id: 10**30 } => "RQ-02",
        { isbn: "12345" } => "RQ-03",
        { isbn: 9_789_999_000_035 } => "RQ-01",
        { volume: "3" } => "RQ-01",
        { volume: 1.5 } => "RQ-01",
        { tracking: "false" } => "RQ-01",
        { tag_ids: [ "1" ] } => "RQ-01",
        { new_series_name: { a: 1 } } => "RQ-01"
      }.each do |attrs, expected|
        register(**attrs)
        expect(code).to eq(expected), "#{attrs}: #{code}"
      end

      expect([ UserBook.count, Book.count, user.series.count ]).to eq [ 0, 0, 0 ]
    end

    it "新刊候補（対象外にしたものも）にある本は、「本棚に追加した」にする" do
      series = create_series(user: user)
      book = create_book(isbn: isbn)
      candidate = user.release_candidates.create!(series: series, book: book, found_at: Time.current, category: :new,
                                                  state: :dismissed, dismiss_reason: :other,
                                                  dismissed_at: Time.current)

      register

      expect(candidate.reload).to have_attributes(state: "added", dismiss_reason: nil, dismissed_at: nil)
    end

    it "取得先の応答を待つ間に同じ本の登録が終わったときは、登録済み（RQ-04）で断る" do
      allow_any_instance_of(BookSources::Fake).to receive(:search).and_wrap_original do |search, *args, **kwargs|
        create_user_book(user: user, book: create_book(isbn: isbn))
        search.call(*args, **kwargs)
      end

      register(new_series_name: "星降る図書室")

      expect(code).to eq "RQ-04"
      expect([ UserBook.count, Book.count, user.series.count ]).to eq [ 1, 1, 0 ]
    end

    it "ほかの人が登録した本は、自分も登録できる" do
      create_user_book(user: create_user, book: create_book(isbn: isbn))

      register

      expect(response).to have_http_status(:created)
    end

    it "登録した本は、検索の結果で登録済みになる" do
      register
      id = response.parsed_body["user_book_id"]

      get "/api/book_search", params: { by: "isbn", q: isbn }

      expect(response.parsed_body["books"].sole["user_book_id"]).to eq id
    end

    it "記録に、入力した値を残さない" do
      log = capture_rails_log(level: :info) do
        register(new_series_name: "秘密のシリーズ名" * 40)
        register(new_series_name: "秘密のシリーズ名", tag_ids: [ 999_999 ])
      end

      expect(log).to include("RQ-03")
      expect(log).not_to include("秘密のシリーズ名", isbn)
    end
  end
end
