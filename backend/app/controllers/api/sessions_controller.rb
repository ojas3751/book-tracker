# ログイン・ログアウト・ログイン中のユーザー（要件定義書 7.5）
#   POST   /api/session  ログイン
#   GET    /api/session  ログイン中のユーザー（ログインしていなければ 401）
#   DELETE /api/session  ログアウト
module Api
  class SessionsController < ApplicationController
    # ログインの試行の回数を数える置き場。DB やファイルには残さない（6.2）。
    # Rails の cache_store はテストで数えない設定（null_store）なので、専用のものを使う
    LOGIN_ATTEMPTS = ActiveSupport::Cache::MemoryStore.new

    # パスワードの総当たりを遅らせる。同じ送り元から、最初の試行から10分の間に5回まで。
    # ログインに成功したら、回数も10分の区切りも消す
    LOGIN_ATTEMPT_LIMIT = 5
    LOGIN_ATTEMPT_WINDOW = 10.minutes

    # ログアウトは、ログインが切れていても成功として返す（画面はどちらでもログイン画面に移るため）
    allow_unauthenticated_access only: %i[create destroy]

    # Rails 標準の rate_limit には、成功したときに回数を消す仕組みが無いので、同じ数え方を自前で書く
    before_action :count_login_attempt, only: :create
    before_action :reject_query_string, only: :create

    def show
      render json: user_json(Current.user)
    end

    def create
      login_id, password = params.expect(:login_id, :password)
      user = User.authenticate_by(login_id: login_id, password: password)
      # 入力した ID やパスワードは、エラーの記録にも書かない（6.2）
      raise ApiError.new(:login_failed, "login failed") unless user

      LOGIN_ATTEMPTS.delete(login_attempts_key)
      start_new_session_for(user)
      render json: user_json(user), status: :created
    end

    def destroy
      resume_session
      terminate_session
      head :no_content
    end

    private

    # 期限は最初の試行のときに決まり、数を足しても延びない（MemoryStore#increment は期限を引き継ぐ）
    def count_login_attempt
      count = LOGIN_ATTEMPTS.increment(login_attempts_key, 1, expires_in: LOGIN_ATTEMPT_WINDOW)
      raise ApiError.new(:too_many_attempts, "rate limited") if count > LOGIN_ATTEMPT_LIMIT
    end

    # ID とパスワードは本文でだけ受け付ける。URL に付けると、ブラウザの履歴や途中の仕組みに残るため、
    # 画面の作りの誤りで URL に付けて送っても、ログインが通らないようにする
    def reject_query_string
      raise ApiError.new(:bad_request, "query string on login") if request.query_string.present?
    end

    def login_attempts_key
      "login-attempts:#{request.remote_ip}"
    end

    def user_json(user)
      { user: { login_id: user.login_id } }
    end
  end
end
