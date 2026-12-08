# 1回のリクエストの間だけ持つ値。ログイン中のユーザーを、コントローラやモデルから参照するために使う
class Current < ActiveSupport::CurrentAttributes
  attribute :session
  delegate :user, to: :session, allow_nil: true
end
