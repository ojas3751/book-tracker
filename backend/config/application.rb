require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
# require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Backend
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # アクセスの記録（どの URL に、どの IP から来たか）は残さない。残すのはエラーだけ（要件定義書 6.2、7.6）。
    # 「Started GET "/..." for <IP>」を書くミドルウェアを外す（「Processing」「Completed」は
    # config/initializers/silence_request_logs.rb で止める）。開発とテストでも同じにして、本番で残るものを手元で確かめられるようにする
    config.middleware.delete Rails::Rack::Logger

    # 400 や 404 で返す例外を、Rails の標準の記録に書かない。壊れた文字を含む URL や本文の例外は、
    # 例外の文に値（検索語、ログインの入力など）が入る。コントローラより前で起きるので、ErrorLog では止められない。
    # コントローラの中で起きたものは、今まで通り ErrorLog に書く
    config.action_dispatch.log_rescued_responses = false

    # ログインの状態を Cookie で持つ（要件定義書 7.5）。API だけのモードでは Cookie の仕組みが外れているので戻す。
    # Rails のセッション（Cookie に中身を入れる仕組み）は使わず、署名付きの Cookie に sessions の id だけを入れる
    config.middleware.use ActionDispatch::Cookies

    # 書き込みの API を受け付ける送り元（Origin）。画面と API が同じ場所にあるとき（本番）は、届いた先と同じ送り元を常に許す。
    # 手元の開発では画面（3001）から Rails（3000）を直接呼ぶので、config/environments/development.rb で足す
    config.x.allowed_origins = []

    # 本の情報の取得先（要件定義書 2.1。app/services/book_sources.rb）。テストでは偽の取得先にする
    config.x.book_source = ENV["BOOK_SOURCE"].presence || "ndl"
  end
end
