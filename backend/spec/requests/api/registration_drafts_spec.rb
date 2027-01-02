require "swagger_helper"

# 登録内容の入力欄の初期値（要件定義書 3.1）。テストは偽の取得先を使う
RSpec.describe "Registration draft API", type: :request do
  let(:user) { create_user }

  before { BookSearch::CACHE.clear }

  path "/api/registration_draft" do
    get "登録内容の入力欄の初期値を返す" do
      tags "registration"
      produces "application/json"
      description "ISBN の本を取得先で調べ、入力欄に出す書誌データ、初期値、自分のシリーズの一覧を返す"
      parameter name: :isbn, in: :query, required: true, schema: { type: :string },
                description: "ハイフンと空白があってもよく、10桁でも13桁でもよい"

      let(:isbn) { "9789999000035" }

      response "200", "初期値" do
        schema "$ref" => "#/components/schemas/RegistrationDraft"
        before { sign_in(user) }

        run_test! do |response|
          expect(response.parsed_body).to include(
            "user_book_id" => nil,
            "series" => [],
            "initial" => { "series_choice" => "new", "series_id" => nil, "new_series_name" => "星降る図書室",
                           "volume" => 3, "preferred_format" => "comic", "tracking" => true }
          )
          expect(response.parsed_body["book"]).to include("title" => "星降る図書室 3", "sales_date" => "2026-04-03")
        end
      end

      response "401", "ログインしていない（AU-01）" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-01"
        end
      end

      response "404", "取得先に無い（RQ-02）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:isbn) { "9789999000998" }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-02"
        end
      end

      response "422", "ISBN の形ではない（RQ-03）" do
        schema "$ref" => "#/components/schemas/Error"
        before { sign_in(user) }

        let(:isbn) { "12345" }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-03"
        end
      end
    end
  end

  describe "初期値の決め方" do
    before { sign_in(user) }

    def draft(isbn)
      get "/api/registration_draft", params: { isbn: isbn }
      expect(response).to have_http_status(:ok)
      response.parsed_body
    end

    it "巻数が取れない本は「なし」。追う判型は本の判型から入れる" do
      expect(draft("9789999000073")["initial"]).to include(
        "series_choice" => "none", "volume" => nil, "new_series_name" => "海辺の時計店",
        "preferred_format" => "tankobon"
      )
    end

    it "タイトルに自分のシリーズの名前か検索キーワードがあれば、そのシリーズ。一致が長い方を選ぶ" do
      create_series(user: user, name: "星降る")
      longer = create_series(user: user, name: "図書室のほう", search_keyword: "星降る 図書室")
      create_series(user: create_user, name: "星降る図書室")

      body = draft("9789999000035")

      expect(body["initial"]).to include("series_choice" => "existing", "series_id" => longer.id)
      expect(body["series"].map { |series| series["name"] }).to contain_exactly("星降る", "図書室のほう")
    end

    it "追う判型が合わないシリーズは選ばない" do
      create_series(user: user, name: "星降る図書室", preferred_format: :comic)

      # 小説版は文庫
      expect(draft("9789999000066")["initial"]["series_id"]).to be_nil
    end

    it "シリーズごとに、最後に登録した購入済みの本の媒体と購入場所を返す" do
      series = create_series(user: user, name: "星降る図書室")
      empty = create_series(user: user, name: "別のシリーズ")
      create_user_book(user: user, series: series, purchase_status: :purchased, read_status: :finished,
                       media_type: :paper, store_tag: store_tag(user, "その他"), created_at: 2.days.ago)
      create_user_book(user: user, series: series, purchase_status: :purchased, read_status: :tsundoku,
                       media_type: :ebook, store_tag: store_tag(user, "Kindle"), created_at: 1.day.ago)
      create_user_book(user: user, series: series)

      last = draft("9789999000035")["series"].to_h { |one| [ one["id"], one["last_purchase"] ] }

      expect(last[series.id]).to eq("media_type" => "ebook", "store_tag_id" => store_tag(user, "Kindle").id)
      expect(last[empty.id]).to be_nil
    end

    it "登録済みの本は、登録の番号を返す" do
      mine = create_user_book(user: user, book: create_book(isbn: "9789999000035", title: "登録した題名 3"))

      body = draft("978-9999-00003-5")

      expect(body["user_book_id"]).to eq mine.id
      expect(body["book"]["title"]).to eq "登録した題名 3"
    end

    it "記録に ISBN を残さない" do
      log = capture_rails_log(level: :info) { draft("9789999000035") }

      expect(log).not_to include("9789999000035")
    end
  end
end
