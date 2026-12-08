# 手元の開発でだけ、画面（Next.js、ポート 3001）から Rails（ポート 3000）を呼べるようにする。
# 本番では画面と API が同じ場所にあり（nginx が /api/ を中継する）、ほかの場所からの呼び出しは要らないので、許可しない。
if Rails.env.development?
  Rails.application.config.middleware.insert_before 0, Rack::Cors do
    allow do
      # config/environments/development.rb に書いた画面の送り元
      origins(*Rails.application.config.x.allowed_origins)

      resource "/api/*",
        headers: :any,
        methods: %i[get post put patch delete options head],
        credentials: true
    end
  end
end
