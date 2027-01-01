# 画面に出すエラーコードの一覧（要件定義書 4.9、7.6）。
# コードは「種類の記号-番号」。記号は次のとおりで、実装しながら足していく
#   AU：ログイン　RQ：リクエスト（形の誤り、見つからない、入力の誤り）　DB：データベース　SV：サーバーの不具合
#   EX：外部 API（本の情報の取得先）
# 一度使ったコードの意味は変えない（エラーの記録をコードで探すため）。使わなくなったら欠番にする
module ErrorCodes
  Entry = Data.define(:code, :status, :message)

  ALL = {
    unauthorized: Entry.new(code: "AU-01", status: 401, message: "ログインしてください"),
    # ID とパスワードのどちらが違うかは返さない（ID があるかを探られないようにするため）
    login_failed: Entry.new(code: "AU-02", status: 401, message: "ID かパスワードが違います"),
    # 別のサイトからの送信（なりすましの送信。CSRF）を断ったとき
    bad_origin: Entry.new(code: "AU-03", status: 403, message: "この画面からは操作できません"),
    too_many_attempts: Entry.new(code: "AU-04", status: 429, message: "ログインの試行が多すぎます。しばらく待ってからもう一度お試しください"),
    bad_request: Entry.new(code: "RQ-01", status: 400, message: "リクエストの形が正しくありません"),
    not_found: Entry.new(code: "RQ-02", status: 404, message: "見つかりませんでした"),
    invalid: Entry.new(code: "RQ-03", status: 422, message: "入力した内容を確かめてください"),
    already_registered: Entry.new(code: "RQ-04", status: 409, message: "この本はすでに登録されています"),
    db_unavailable: Entry.new(code: "DB-01", status: 503, message: "データベースにつながりません"),
    internal: Entry.new(code: "SV-01", status: 500, message: "サーバーで問題が起きました"),
    book_source_failed: Entry.new(code: "EX-01", status: 502, message: "本の情報を取得できませんでした"),
    book_source_busy: Entry.new(code: "EX-02", status: 503, message: "本の情報の取得先が混み合っています。しばらく待ってからもう一度お試しください"),
    book_source_unreadable: Entry.new(code: "EX-03", status: 502, message: "本の情報の取得先の応答を読めませんでした")
  }.freeze

  def self.fetch(kind)
    ALL.fetch(kind)
  end
end
