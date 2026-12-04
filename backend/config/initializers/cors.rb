# 手元の開発でだけ、画面（Next.js、ポート 3001）から Rails（ポート 3000）を呼べるようにする。
# 本番では画面と API が同じ場所にあり（nginx が /api/ を中継する）、ほかの場所からの呼び出しは要らないので、許可しない。
if Rails.env.development?
  Rails.application.config.middleware.insert_before 0, Rack::Cors do
    allow do
      origins "http://localhost:3001", "http://127.0.0.1:3001"

      resource "/api/*",
        headers: :any,
        methods: %i[get post put patch delete options head],
        credentials: true
    end
  end
end
