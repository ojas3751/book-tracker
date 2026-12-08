require "rails_helper"

RSpec.describe "エラーの応答と記録", type: :request do
  describe "ログインしていないとき（7.5）" do
    it "どの API も 401（AU-01）を返す。存在しない URL でも、あるかどうかを教えない" do
      get "/api/no-such-api"
      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig("error", "code")).to eq "AU-01"
    end

    it "ヘルスチェックは、ログインしなくても使える" do
      get "/api/health"
      expect(response).to have_http_status(:ok)
    end
  end

  describe "どの API にも当たらない URL" do
    before { sign_in(create_user) }

    it "決まった形の 404 を返す" do
      get "/api/no-such-api/1.json"

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to match(
        "error" => { "code" => "RQ-02", "receipt" => match(/\A[0-9a-f]{8}\z/), "message" => "見つかりませんでした" }
      )
    end

    it "POST でも同じ形の 404 を返す" do
      post "/api/no-such-api"
      expect(response.parsed_body.dig("error", "code")).to eq "RQ-02"
    end
  end

  describe "エラーの記録（6.2、7.6）" do
    before { sign_in(create_user) }

    it "受付番号を含む JSON を1行書き、IP アドレスと URL のクエリは書かない" do
      log = capture_rails_log { get "/api/no-such-api?q=secret-search-word" }

      receipt = response.parsed_body.dig("error", "receipt")
      lines = log.lines.select { |line| line.include?(receipt) }
      expect(lines.size).to eq 1
      expect(JSON.parse(lines.first)).to include(
        "receipt" => receipt, "code" => "RQ-02", "status" => 404, "method" => "GET", "path" => "/api/no-such-api"
      )
      expect(log).not_to include("127.0.0.1")
      expect(log).not_to include("secret-search-word")
    end

    it "受付番号は1回ごとに変わる" do
      get "/api/no-such-api"
      first = response.parsed_body.dig("error", "receipt")
      get "/api/no-such-api"
      expect(response.parsed_body.dig("error", "receipt")).not_to eq first
    end
  end

  describe "アクセスの記録（6.2、7.6）" do
    it "成功したリクエストでは、URL や IP アドレスを記録しない" do
      log = capture_rails_log { get "/api/health?q=secret-search-word" }

      expect(response).to have_http_status(:ok)
      expect(log).not_to match(/Started|Processing|Completed/)
      expect(log).not_to include("127.0.0.1")
      expect(log).not_to include("/api/health")
      expect(log).not_to include("secret-search-word")
    end
  end
end
