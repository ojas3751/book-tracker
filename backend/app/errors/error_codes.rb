# 画面に出すエラーコードの一覧（要件定義書 4.9、7.6）。
# コードは「種類の記号-番号」。記号は次のとおりで、実装しながら足していく
#   AU：ログイン　RQ：リクエスト（形の誤り、見つからない、入力の誤り）　DB：データベース　SV：サーバーの不具合
# 一度使ったコードの意味は変えない（エラーの記録をコードで探すため）。使わなくなったら欠番にする
module ErrorCodes
  Entry = Data.define(:code, :status, :message)

  ALL = {
    unauthorized: Entry.new(code: "AU-01", status: 401, message: "ログインしてください"),
    bad_request: Entry.new(code: "RQ-01", status: 400, message: "リクエストの形が正しくありません"),
    not_found: Entry.new(code: "RQ-02", status: 404, message: "見つかりませんでした"),
    invalid: Entry.new(code: "RQ-03", status: 422, message: "入力した内容を確かめてください"),
    db_unavailable: Entry.new(code: "DB-01", status: 503, message: "データベースにつながりません"),
    internal: Entry.new(code: "SV-01", status: 500, message: "サーバーで問題が起きました")
  }.freeze

  def self.fetch(kind)
    ALL.fetch(kind)
  end
end
