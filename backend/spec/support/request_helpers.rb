# API のテスト（type: :request）の補助
module RequestHelpers
  # テストの中の画面の送り元。request spec が使う URL（http://www.example.com）と同じにする
  SAME_ORIGIN = "http://www.example.com".freeze

  # ログインする。ブラウザと同じく、以後のリクエストに Cookie が付く
  def sign_in(user, password: RecordHelpers::TEST_PASSWORD)
    post "/api/session", params: { login_id: user.login_id, password: password }, as: :json
    expect(response).to have_http_status(:created)
  end
end

# 書き込みの API は、送り元（Origin）が画面と同じでないと断る（app/controllers/concerns/origin_check.rb）。
# ブラウザが自動で付けるのと同じく、テストでも既定で付ける。
#   変えたいとき：headers に "Origin" を渡す（nil なら付けない）
#   rswag の例で変えたいとき：response "403", "...", origin: "http://evil.example" のようにメタデータで渡す（:none なら付けない）
module DefaultOriginHeader
  def process(method, path, **args)
    headers = (args[:headers] || {}).to_h.dup
    unless headers.key?("Origin")
      origin = RSpec.current_example&.metadata&.fetch(:origin, RequestHelpers::SAME_ORIGIN)
      headers["Origin"] = origin unless origin == :none
    end
    super(method, path, **args, headers: headers.compact)
  end
end
ActionDispatch::Integration::Session.prepend(DefaultOriginHeader)

RSpec.configure do |config|
  config.include RequestHelpers, type: :request
  config.include ActiveSupport::Testing::TimeHelpers

  # ログインの試行の回数は、テストごとに数え直す
  config.before { Api::SessionsController::LOGIN_ATTEMPTS.clear }
end
