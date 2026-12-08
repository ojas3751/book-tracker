# ログインの確かめ方（要件定義書 7.5）。Rails 標準の認証の雛形（bin/rails generate authentication）の作りに合わせ、API 用に書いた。
# - ログインの状態は sessions テーブルに置き、ブラウザには署名付きの Cookie で sessions の id だけを持たせる
# - Cookie は JavaScript から読めず（HttpOnly）、別のサイトからの送信には付かない（SameSite=Lax）
# - どの API も、ログインしていなければ 401（AU-01）。ログインなしで使わせる API だけ allow_unauthenticated_access を書く
module Authentication
  extend ActiveSupport::Concern

  COOKIE_NAME = :session_id

  included do
    before_action :require_authentication
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private

  def require_authentication
    resume_session || raise(ApiError.new(:unauthorized, "not logged in"))
  end

  def resume_session
    Current.session ||= find_session_by_cookie
  end

  def find_session_by_cookie
    session = Session.find_by(id: cookies.signed[COOKIE_NAME]) if cookies.signed[COOKIE_NAME]
    return unless session

    if session.expired?
      session.destroy!
      cookies.delete(COOKIE_NAME)
      return
    end

    # 使っている間は、切れるまでの期間を延ばす
    if session.needs_refresh?
      session.touch
      write_session_cookie(session)
    end
    session
  end

  def start_new_session_for(user)
    # 切れたまま残っているログインの記録を片づける
    user.sessions.where(updated_at: ...Session::LIFETIME.ago).delete_all
    Current.session = user.sessions.create!
    write_session_cookie(Current.session)
  end

  def terminate_session
    Current.session&.destroy!
    Current.session = nil
    cookies.delete(COOKIE_NAME)
  end

  def write_session_cookie(session)
    cookies.signed[COOKIE_NAME] = {
      value: session.id,
      expires: session.expires_at,
      httponly: true,
      same_site: :lax,
      # 当面は HTTP なので付けられない。HTTPS にしたら自動で付く（7.4）
      secure: request.ssl?
    }
  end
end
