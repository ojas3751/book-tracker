# エラーの記録（要件定義書 6.2、7.6）。1件を JSON の1行で書く。本番では CloudWatch Logs に送る。
# 受付番号（receipt）を画面にも出し、記録はこの番号で探す。
# 個人を特定できる情報は入れない：IP アドレス、URL のクエリ（検索語が入る）、リクエストの中身は書かない
module ErrorLog
  # メッセージに登録した内容が入るおそれがある例外。種類だけを書き、メッセージは書かない
  #   StatementInvalid：失敗した SQL の文と値を含む
  #   ParseError：読めなかったリクエストの中身を含む
  #   BadRequest：読めなかった URL のクエリや本文の値を含む
  MESSAGE_EXCLUDED = [
    ActiveRecord::StatementInvalid,
    ActionDispatch::Http::Parameters::ParseError,
    ActionController::BadRequest
  ].freeze

  MESSAGE_MAX_LENGTH = 500
  BACKTRACE_LINES = 10

  def self.write(entry:, receipt:, exception:, request:)
    server_error = entry.status >= 500
    payload = {
      time: Time.current.iso8601(3),
      receipt: receipt,
      code: entry.code,
      status: entry.status,
      method: request.request_method,
      path: request.path,
      exception: exception.class.name,
      message: message_of(exception),
      backtrace: (backtrace_of(exception) if server_error)
    }.compact

    Rails.logger.public_send(server_error ? :error : :warn, payload.to_json)
  end

  def self.message_of(exception)
    return if MESSAGE_EXCLUDED.any? { |klass| exception.is_a?(klass) }

    exception.message.truncate(MESSAGE_MAX_LENGTH)
  end
  # アプリのコードの行だけに絞る。gem の中だけで起きて何も残らないときは、絞らずに書く
  def self.backtrace_of(exception)
    lines = exception.backtrace || []
    cleaned = Rails.backtrace_cleaner.clean(lines)
    (cleaned.presence || lines).first(BACKTRACE_LINES)
  end

  private_class_method :message_of, :backtrace_of
end
