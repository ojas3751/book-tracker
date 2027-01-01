# Puma が Rails の前で断ったリクエストなどを記録に書くときに、URL のクエリ、IP アドレス、ヘッダー、本文を出さない
# （要件定義書 7.6、Issue #142）。Puma の既定は、リクエストの行（クエリと IP）と例外の文を書き、
# 例外の文には、ヘッダーの値（ログインの Cookie を含む）が入ることがある。
# 残すのは、時刻、何の誤りか、例外の種類、起きた場所だけ。config/puma.rb から読み込む
require "puma/error_logger"

module PumaErrorLogWithoutRequest
  def title(options = {})
    text = options[:text].to_s
    # 暗号化の接続の誤りは、見出しに相手の IP が入る
    text = "SSL error" if text.start_with?("SSL error")
    error = options[:error]

    line = "#{Time.now} #{text}"
    line += ": #{error.class} (#{error.backtrace&.first || 'no backtrace'})" if error
    line
  end

  # PUMA_DEBUG を付けたときに、ヘッダーと本文を書く部分
  def request_dump(_request)
    "(request is not logged)"
  end
end

Puma::ErrorLogger.prepend(PumaErrorLogWithoutRequest)
