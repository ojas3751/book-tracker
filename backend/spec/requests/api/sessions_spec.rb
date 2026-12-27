require "swagger_helper"

# ログイン・ログアウト・ログイン中のユーザー（要件定義書 7.5）
RSpec.describe "Session API", type: :request do
  let(:user) { create_user(login_id: "owner") }

  path "/api/session" do
    post "ログインする" do
      tags "session"
      consumes "application/json"
      produces "application/json"
      description "ID とパスワードは本文でだけ受け付け、URL に ? で何か付けた送信は 400（RQ-01）。成功すると、ログインの状態を持つ Cookie（HttpOnly、SameSite=Lax）を返す。書き込みの API は、送り元（Origin）が画面と同じでないと 403（AU-03）"
      parameter name: :credentials, in: :body, schema: {
        type: :object,
        properties: {
          login_id: { type: :string },
          password: { type: :string }
        },
        required: %w[login_id password]
      }

      let(:credentials) { { login_id: user.login_id, password: RecordHelpers::TEST_PASSWORD } }

      response "201", "ログインした" do
        schema "$ref" => "#/components/schemas/CurrentUser"

        run_test! do |response|
          expect(response.parsed_body).to eq("user" => { "login_id" => "owner" })
          expect(user.sessions.count).to eq 1
        end
      end

      response "401", "ID かパスワードが違う（AU-02）" do
        schema "$ref" => "#/components/schemas/Error"
        let(:credentials) { { login_id: user.login_id, password: "wrong-password-123" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-02"
          expect(response.headers["Set-Cookie"]).to be_nil
        end
      end

      response "400", "ID かパスワードが無い（RQ-01）" do
        schema "$ref" => "#/components/schemas/Error"
        let(:credentials) { { login_id: user.login_id } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "RQ-01"
        end
      end

      response "403", "別のサイトからの送信（AU-03）", origin: "http://evil.example" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-03"
          expect(Session.count).to eq 0
        end
      end

      response "429", "試行が多すぎる（AU-04）" do
        schema "$ref" => "#/components/schemas/Error"

        before do
          5.times { post "/api/session", params: { login_id: "owner", password: "wrong-password-123" }, as: :json }
        end

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-04"
        end
      end
    end

    get "ログイン中のユーザーを返す" do
      tags "session"
      produces "application/json"

      response "200", "ログインしている" do
        schema "$ref" => "#/components/schemas/CurrentUser"
        before { sign_in(user) }

        run_test! do |response|
          expect(response.parsed_body).to eq("user" => { "login_id" => "owner" })
        end
      end

      response "401", "ログインしていない（AU-01）" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-01"
        end
      end
    end

    delete "ログアウトする" do
      tags "session"
      description "ログインが切れていても 204 を返す"

      response "204", "ログアウトした" do
        before { sign_in(user) }

        run_test! do
          expect(Session.count).to eq 0
        end
      end
    end
  end

  describe "ログインの Cookie" do
    it "JavaScript から読めず、別のサイトからの送信に付かず、30日で切れる" do
      freeze_time do
        sign_in(user)
        cookie = response.headers["Set-Cookie"]
        expect(cookie).to include("session_id=")
        expect(cookie).to match(/httponly/i)
        expect(cookie).to match(/samesite=lax/i)
        expect(cookie).to include("expires=#{30.days.from_now.httpdate}")
      end
    end

    it "Cookie の中身を書き換えると、ログインしていない扱いになる" do
      sign_in(user)
      cookies[:session_id] = Session.last.id.to_s
      get "/api/session"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "ログインが切れるまでの期間" do
    it "最後に使ってから30日を過ぎると切れる" do
      sign_in(user)
      travel 30.days + 1.minute
      get "/api/session"
      expect(response).to have_http_status(:unauthorized)
    end

    # 署名付きの Cookie は期限も署名の中に入るので、ブラウザが期限を無視して送っても読めない
    it "切れた Cookie を送られても受け付けない（Cookie の期限はブラウザ任せにしない）" do
      sign_in(user)
      stale_cookie = cookies[:session_id]
      travel 30.days + 1.minute
      cookies[:session_id] = stale_cookie
      get "/api/session"
      expect(response).to have_http_status(:unauthorized)
    end

    it "切れたまま残っている記録は、次のログインで片づける" do
      sign_in(user)
      travel 30.days + 1.minute
      sign_in(user)
      expect(user.sessions.count).to eq 1
    end

    it "使っている間は延びる" do
      sign_in(user)
      travel 20.days
      get "/api/session"
      expect(response).to have_http_status(:ok)
      travel 20.days
      get "/api/session"
      expect(response).to have_http_status(:ok)
    end

    it "使ってから1時間たつまでは、延ばすための書き込みをしない" do
      sign_in(user)
      expect { travel(30.minutes) { get "/api/session" } }.not_to(change { Session.last.updated_at })
    end
  end

  describe "ログアウト" do
    it "ログアウトしたあとは、同じ Cookie でもログインしていない扱いになる" do
      sign_in(user)
      old_cookie = cookies[:session_id]
      delete "/api/session"
      cookies[:session_id] = old_cookie
      get "/api/session"
      expect(response).to have_http_status(:unauthorized)
    end

    it "ログインしていなくても 204 を返す" do
      delete "/api/session"
      expect(response).to have_http_status(:no_content)
    end
  end

  describe "ログインの試行の制限" do
    def fail_login(times)
      times.times { post "/api/session", params: { login_id: "owner", password: "wrong-password-123" }, as: :json }
    end

    before { user }

    it "5回目までは試せる" do
      fail_login(4)
      sign_in(user)
    end

    it "5回を超えると、正しいパスワードでも断る。最初の試行から10分たてば、またログインできる" do
      fail_login(5)
      post "/api/session", params: { login_id: "owner", password: RecordHelpers::TEST_PASSWORD }, as: :json
      expect(response).to have_http_status(:too_many_requests)

      travel 10.minutes - 1.second
      post "/api/session", params: { login_id: "owner", password: RecordHelpers::TEST_PASSWORD }, as: :json
      expect(response).to have_http_status(:too_many_requests)

      travel 2.seconds
      sign_in(user)
    end

    it "ログインに成功したら、回数と10分の区切りを消す" do
      fail_login(4)
      sign_in(user)

      # 回数が消えているので、また5回まで試せる
      travel 9.minutes
      fail_login(5)
      expect(response.parsed_body.dig("error", "code")).to eq "AU-02"

      # 10分の区切りは、成功のあとの最初の試行（9分後）から数え直している。
      # 最初の区切りのまま（10分後に切れる）なら、11分後のここでは数え直しになっている
      travel 2.minutes
      post "/api/session", params: { login_id: "owner", password: RecordHelpers::TEST_PASSWORD }, as: :json
      expect(response).to have_http_status(:too_many_requests)
    end
  end

  describe "URL に付けた送信" do
    before { user }

    let(:query) { { login_id: "owner", password: RecordHelpers::TEST_PASSWORD }.to_query }

    it "正しい ID とパスワードでも、URL に付けて送るとログインできない" do
      post "/api/session?#{query}"
      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig("error", "code")).to eq "RQ-01"
      expect(Session.count).to eq 0
    end

    it "本文が正しくても、URL に付いていれば断り、記録に値を書かない" do
      log = capture_rails_log(level: :info) do
        post "/api/session?#{query}", params: { login_id: "owner", password: RecordHelpers::TEST_PASSWORD }, as: :json
      end
      expect(response).to have_http_status(:bad_request)
      expect(log).to include("RQ-01")
      expect(log).not_to include(RecordHelpers::TEST_PASSWORD)
      expect(log).not_to include(CGI.escape(RecordHelpers::TEST_PASSWORD))
    end
  end

  describe "送り元の確認（CSRF）" do
    it "Origin が無い書き込みは断る" do
      post "/api/session", params: { login_id: "owner", password: RecordHelpers::TEST_PASSWORD }, as: :json,
                           headers: { "Origin" => nil }
      expect(response.parsed_body.dig("error", "code")).to eq "AU-03"
    end

    it "ログイン中でも、別のサイトからの書き込みは断る" do
      sign_in(user)
      delete "/api/session", headers: { "Origin" => "http://evil.example" }
      expect(response).to have_http_status(:forbidden)
      expect(Session.count).to eq 1
    end

    it "読み出し（GET）は Origin を確かめない" do
      sign_in(user)
      get "/api/session", headers: { "Origin" => nil }
      expect(response).to have_http_status(:ok)
    end
  end

  describe "エラーの記録（6.2）" do
    it "入力した ID とパスワードを書かない（本番と同じ細かさの記録で）" do
      user
      log = capture_rails_log(level: :info) do
        post "/api/session", params: { login_id: "owner", password: "wrong-password-xyz" }, as: :json
      end
      expect(log).to include("AU-02")
      expect(log).not_to include("owner")
      expect(log).not_to include("wrong-password-xyz")
    end
  end
end
