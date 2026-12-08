# ログイン・ログアウト・ログイン中のユーザー（要件定義書 7.5）
#   POST   /api/session  ログイン
#   GET    /api/session  ログイン中のユーザー（ログインしていなければ 401）
#   DELETE /api/session  ログアウト
module Api
  class SessionsController < ApplicationController
    # ログインの試行の回数を数える置き場。DB やファイルには残さない（6.2）。
    # Rails の cache_store はテストで数えない設定（null_store）なので、専用のものを使う
    LOGIN_ATTEMPTS = ActiveSupport::Cache::MemoryStore.new

    # ログアウトは、ログインが切れていても成功として返す（画面はどちらでもログイン画面に移るため）
    allow_unauthenticated_access only: %i[create destroy]

    # パスワードの総当たりを遅らせる。同じ送り元から10分に3回まで（成功したログインも数える）
    rate_limit to: 3, within: 10.minutes, only: :create, store: LOGIN_ATTEMPTS,
               with: -> { raise ApiError.new(:too_many_attempts, "rate limited") }

    def show
      render json: user_json(Current.user)
    end

    def create
      login_id, password = params.expect(:login_id, :password)
      user = User.authenticate_by(login_id: login_id, password: password)
      # 入力した ID やパスワードは、エラーの記録にも書かない（6.2）
      raise ApiError.new(:login_failed, "login failed") unless user

      start_new_session_for(user)
      render json: user_json(user), status: :created
    end

    def destroy
      resume_session
      terminate_session
      head :no_content
    end

    private

    def user_json(user)
      { user: { login_id: user.login_id } }
    end
  end
end
