require "swagger_helper"

# 本の登録の検索（要件定義書 3.1）。テストは偽の取得先を使う
RSpec.describe "Book search API", type: :request do
  let(:user) { create_user }

  before do
    BookSearch::CACHE.clear
    # 429 の再試行で、テストを待たせない
    stub_const("BookSearch::RETRY_WAITS", [ 0, 0 ])
  end

  path "/api/book_search" do
    get "本を検索する" do
      tags "book_search"
      produces "application/json"
      description "取得先（今は NDL サーチ）を検索して、ISBN ごとに1件にまとめ、発売日の新しい順に返す。" \
                  "ISBN の無い本は含まない。同じ検索の結果は10分の間メモリに残す。" \
                  "取得先が混み合っている（429）ときは、間を空けて2回まで呼び直す"
      parameter name: :by, in: :query, required: true, schema: { type: :string, enum: %w[title author isbn] },
                description: "検索する項目"
      parameter name: :q, in: :query, required: true, schema: { type: :string, maxLength: 255 },
                description: "検索語。ISBN はハイフンと空白があってもよく、10桁でも13桁でもよい"

      let(:by) { "title" }
      let(:q) { "星降る図書室" }

      response "200", "検索の結果" do
        schema "$ref" => "#/components/schemas/BookSearchResult"
        before { sign_in(user) }

        run_test! do |response|
          books = response.parsed_body["books"]
          expect(books.map { |book| book["isbn"] }).to eq %w[
            9789999000059 9789999000035 9789999000042 9789999000066 9789999000028 9789999000011
          ]
          expect(books.last).to include("title" => "星降る図書室 1", "volume" => 1, "sales_date" => "2025-04-04",
                                        "user_book_id" => nil)
          expect(response.parsed_body["truncated"]).to be false
        end
      end

      response "400", "検索する項目か検索語が無い（RQ-01）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:q) { "  " }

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

      response "422", "ISBN の形ではない、検索語が長すぎる（RQ-03）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:by) { "isbn" }
        let(:q) { "12345" }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-03"
        end
      end

      response "502", "取得先から取れない（EX-01）、応答を読めない（EX-03）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:q) { BookSources::Fake::FAILURE_KEYWORD }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "EX-01"
        end
      end

      response "503", "取得先が混み合っている（EX-02）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:q) { BookSources::Fake::BUSY_KEYWORD }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "EX-02"
        end
      end
    end
  end

  describe "登録済みの目印" do
    it "自分が登録した本だけに付く" do
      mine = create_user_book(user: user, book: create_book(isbn: "9789999000011"))
      create_user_book(user: create_user, book: create_book(isbn: "9789999000028"))
      sign_in(user)

      get "/api/book_search", params: { by: "title", q: "星降る図書室" }

      marks = response.parsed_body["books"].to_h { |book| [ book["isbn"], book["user_book_id"] ] }
      expect(marks["9789999000011"]).to eq mine.id
      expect(marks["9789999000028"]).to be_nil
    end
  end

  describe "ほかの項目と誤り" do
    before { sign_in(user) }

    it "著者と ISBN で検索できる" do
      get "/api/book_search", params: { by: "author", q: "見本太郎" }
      expect(response.parsed_body["books"].size).to eq 2

      get "/api/book_search", params: { by: "isbn", q: "978-9999-00007-3" }
      expect(response.parsed_body["books"].map { |book| book["title"] }).to eq [ "海辺の時計店" ]
    end

    it "知らない項目と長すぎる検索語は断る" do
      get "/api/book_search", params: { by: "publisher", q: "架空" }
      expect(response.parsed_body.dig("error", "code")).to eq "RQ-01"

      get "/api/book_search", params: { by: "title", q: "架" * 256 }
      expect(response.parsed_body.dig("error", "code")).to eq "RQ-03"
    end

    it "成功しても失敗しても、記録に検索語を残さない" do
      log = capture_rails_log(level: :info) do
        get "/api/book_search", params: { by: "title", q: "星降る図書室" }
        get "/api/book_search", params: { by: "title", q: BookSources::Fake::FAILURE_KEYWORD }
      end

      expect(log).to include("EX-01")
      expect(log).not_to include("星降る", BookSources::Fake::FAILURE_KEYWORD, CGI.escape("星降る"))
    end
  end
end
