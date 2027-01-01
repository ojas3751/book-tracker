require "rails_helper"

# 例外の種類ごとに、どのエラーコードで返すか（app/controllers/concerns/error_handling.rb）
RSpec.describe ErrorHandling, type: :controller do
  controller(ApplicationController) do
    # ここでは例外の扱いだけを確かめる。ログインの確認は spec/requests/api/sessions_spec.rb
    allow_unauthenticated_access

    def index
      raise self.class.error_to_raise
    end

    class << self
      attr_accessor :error_to_raise
    end
  end

  def raising(error)
    controller.class.error_to_raise = error
    get :index
    response.parsed_body["error"]
  end

  it "想定していない例外は 500（SV-01）" do
    expect(raising(RuntimeError.new("boom"))["code"]).to eq "SV-01"
    expect(response).to have_http_status(:internal_server_error)
  end

  it "DB につながらないときは 503（DB-01）" do
    expect(raising(ActiveRecord::ConnectionNotEstablished.new)["code"]).to eq "DB-01"
    expect(response).to have_http_status(:service_unavailable)
  end

  it "必要なパラメータがないときは 400（RQ-01）" do
    expect(raising(ActionController::ParameterMissing.new(:book))["code"]).to eq "RQ-01"
    expect(response).to have_http_status(:bad_request)
  end

  it "データが見つからないときは 404（RQ-02）" do
    expect(raising(ActiveRecord::RecordNotFound.new)["code"]).to eq "RQ-02"
    expect(response).to have_http_status(:not_found)
  end

  it "入力チェックに通らないときは 422（RQ-03）" do
    invalid = Book.new.tap(&:validate)
    expect(raising(ActiveRecord::RecordInvalid.new(invalid))["code"]).to eq "RQ-03"
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "ApiError は渡した種類のコードで返す" do
    expect(raising(ApiError.new(:unauthorized))["code"]).to eq "AU-01"
    expect(response).to have_http_status(:unauthorized)
  end

  it "本の情報の取得先の失敗は EX で返す" do
    expect(raising(BookSources::RequestFailed.new("x"))["code"]).to eq "EX-01"
    expect(response).to have_http_status(:bad_gateway)
    expect(raising(BookSources::RateLimited.new("x"))["code"]).to eq "EX-02"
    expect(response).to have_http_status(:service_unavailable)
    expect(raising(BookSources::InvalidResponse.new("x"))["code"]).to eq "EX-03"
    expect(response).to have_http_status(:bad_gateway)
  end

  it "例外のメッセージは画面に返さない" do
    body = raising(RuntimeError.new("内部の詳しい情報"))
    expect(body["message"]).to eq "サーバーで問題が起きました"
    expect(response.body).not_to include("内部の詳しい情報")
  end

  describe "エラーの記録" do
    it "サーバーの不具合は、どこで起きたか（backtrace）を書く" do
      log = capture_rails_log { raising(RuntimeError.new("boom")) }
      entry = JSON.parse(log.lines.find { |l| l.include?('"code":"SV-01"') })
      expect(entry).to include("exception" => "RuntimeError", "message" => "boom")
      expect(entry["backtrace"]).to be_present
    end

    it "読めなかったリクエストはメッセージを書かない（送られた値が入るおそれがあるため）" do
      error = ActionController::BadRequest.new("Invalid encoding for parameter: ひみつの検索語")
      log = capture_rails_log { raising(error) }
      expect(log).not_to include("ひみつの検索語")
      expect(log).to include("ActionController::BadRequest")
    end

    it "SQL の失敗はメッセージを書かない（登録した内容が入るおそれがあるため）" do
      error = ActiveRecord::StatementInvalid.new("INSERT INTO user_books (memo) VALUES ('ひみつのメモ')")
      log = capture_rails_log { raising(error) }
      expect(log).not_to include("ひみつのメモ")
      expect(log).to include("ActiveRecord::StatementInvalid")
    end
  end
end

RSpec.describe ApiError do
  it "一覧にない種類は作れない" do
    expect { ApiError.new(:no_such_kind) }.to raise_error(KeyError)
  end
end
