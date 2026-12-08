# なりすましの送信（CSRF）を防ぐ（要件定義書 7.5）。
# ログインを Cookie で持つので、別のサイトのページから、ログイン中のブラウザに書き込みの API を送らせる攻撃が考えられる。
# Cookie の SameSite=Lax（app/controllers/concerns/authentication.rb）に加えて、書き込みの API では
# ブラウザが自動で付ける送り元（Origin）を確かめ、画面と同じ場所からでなければ 403（AU-03）にする。
# Origin が無い送信（ブラウザ以外から）も断る
module OriginCheck
  extend ActiveSupport::Concern

  READ_ONLY_METHODS = %w[GET HEAD OPTIONS].freeze

  included do
    before_action :verify_origin
  end

  private

  def verify_origin
    return if READ_ONLY_METHODS.include?(request.request_method)
    return if allowed_origin?(request.headers["Origin"])

    raise ApiError.new(:bad_origin, "origin not allowed")
  end

  def allowed_origin?(origin)
    return false if origin.blank?

    # 本番では nginx が Host をそのまま Rails に渡すので、画面と同じ送り元なら base_url と一致する
    origin == request.base_url || Rails.application.config.x.allowed_origins.include?(origin)
  end
end
