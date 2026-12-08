# ログインの状態（要件定義書 7.5）。ログインするたびに1行作り、ログアウトで消す。
# 最後に使ってから LIFETIME がたつと切れる。使っている間は updated_at を進めて延ばす
class Session < ApplicationRecord
  LIFETIME = 30.days
  # 使うたびに DB に書かないよう、延ばすのは前回から少し時間がたったときだけにする
  REFRESH_INTERVAL = 1.hour

  belongs_to :user

  def expired?(now = Time.current)
    updated_at < now - LIFETIME
  end

  def needs_refresh?(now = Time.current)
    updated_at < now - REFRESH_INTERVAL
  end

  def expires_at
    updated_at + LIFETIME
  end
end
