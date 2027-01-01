require "rails_helper"

# 壊れた文字を含む送信でも、値を記録に残さない（要件定義書 7.6、Issue #100）
RSpec.describe "壊れた文字を含む送信", type: :request do
  secret = "SECRETVALUE"
  form = { "Content-Type" => "application/x-www-form-urlencoded" }

  {
    # % の誤りは、テストの道具が URL にできないので、クエリを直接渡す
    "URL のクエリの % の書き方が誤り" => [ :get, "/api/book_search", { env: { "QUERY_STRING" => "by=title&q=#{secret}%ZZ" } } ],
    "URL のクエリの文字が途中で切れている" => [ :get, "/api/book_search?by=title&q=#{secret}%E6%98", {} ],
    "ログインの要らない API のクエリ" => [ :get, "/api/health", { env: { "QUERY_STRING" => "password=#{secret}%ZZ" } } ],
    "クエリの名前の組み合わせが矛盾している" => [ :get, "/api/health?a=#{secret}&a[b]=#{secret}", {} ],
    "ログインの本文（フォームの形）の % が誤り" => [ :post, "/api/session", { params: "login_id=#{secret}%ZZ&password=#{secret}", headers: form } ],
    "ログインの本文（フォームの形）の文字が途中で切れている" => [ :post, "/api/session", { params: "login_id=#{secret}%E6%98&password=x", headers: form } ],
    "ログインの本文（JSON）が壊れている" => [ :post, "/api/session", { params: "{\"password\":\"#{secret}", headers: { "Content-Type" => "application/json" } } ]
  }.each do |name, (method, url, options)|
    [ false, true ].each do |signed_in|
      it "#{name}#{'（ログイン中）' if signed_in}でも、値を記録に残さない" do
        sign_in(create_user) if signed_in

        log = capture_rails_log(level: :info) { process(method, url, **options) }

        leaked = log.lines.select { |line| line.include?(secret) }.map { |line| line.strip.truncate(300) }
        expect(leaked).to eq([]), "status=#{response.status}\n#{leaked.join("\n")}"
      end
    end
  end
end
