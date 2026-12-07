# 例外を、決まった形の JSON で返す共通の処理（要件定義書 4.9、7.6）。
#   { "error": { "code": "RQ-02", "receipt": "3f9a1c2b", "message": "見つかりませんでした" } }
# 処理の詳しい中身は画面に返さず、エラーの記録（ErrorLog）にだけ書く
module ErrorHandling
  extend ActiveSupport::Concern

  included do
    # rescue_from は後に書いたものが先に効く。想定していない例外を受けるものを最初に書く
    rescue_from StandardError do |e|
      render_error(:internal, e)
    end
    rescue_from ActiveRecord::ConnectionNotEstablished do |e|
      render_error(:db_unavailable, e)
    end
    rescue_from ActionController::BadRequest, ActionController::ParameterMissing,
                ActionDispatch::Http::Parameters::ParseError do |e|
      render_error(:bad_request, e)
    end
    rescue_from ActiveRecord::RecordNotFound do |e|
      render_error(:not_found, e)
    end
    rescue_from ActiveRecord::RecordInvalid do |e|
      render_error(:invalid, e)
    end
    rescue_from ApiError do |e|
      render_error(e.kind, e)
    end
  end

  private

  def render_error(kind, exception)
    entry = ErrorCodes.fetch(kind)
    receipt = SecureRandom.hex(4)
    ErrorLog.write(entry: entry, receipt: receipt, exception: exception, request: request)
    render json: { error: { code: entry.code, receipt: receipt, message: entry.message } }, status: entry.status
  end
end
