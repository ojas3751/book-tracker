# 本の情報の取得先（要件定義書 2.1）。取得先ごとの部品（Ndl など）が、呼び出しと、応答をアプリ共通の形（Record）に
# 直すことを受け持つ。画面、DB、新刊の除外や分類は共通の形だけを見る。
# 部品はどれも search(title:, author:, isbn:) を持ち、SearchResult を返す
module BookSources
  # 設定（config.x.book_source）で選ぶ部品。楽天（M2-8）と Amazon はここに足す
  ADAPTERS = { "ndl" => "Ndl", "fake" => "Fake" }.freeze

  # 文字の列の長さの上限（Book の入力チェックと同じ）
  MAX_LENGTH = 255

  def self.current
    const_get(ADAPTERS.fetch(Rails.configuration.x.book_source)).new
  end

  # 共通の形の1件。volume 以外は books の列と同じ名前。取得先に無い情報は nil
  Record = Data.define(:isbn, :title, :sub_title, :series_name, :authors, :title_kana, :author_kana, :publisher,
                       :sales_date_raw, :sales_date, :volume, :book_format, :cover_url, :item_url, :source) do
    def initialize(title:, source:, isbn: nil, sub_title: nil, series_name: nil, authors: nil, title_kana: nil,
                   author_kana: nil, publisher: nil, sales_date_raw: nil, sales_date: nil, volume: nil,
                   book_format: nil, cover_url: nil, item_url: nil)
      short = ->(value) { value.presence&.truncate(MAX_LENGTH) }
      super(
        isbn:, source:, sales_date:, volume:, book_format:, cover_url:, item_url:,
        title: short.(title), sub_title: short.(sub_title), series_name: short.(series_name),
        authors: short.(authors), title_kana: short.(title_kana), author_kana: short.(author_kana),
        publisher: short.(publisher), sales_date_raw: short.(sales_date_raw)
      )
    end
  end

  # truncated は、取得先の件数の上限で一部しか取れなかったとき true
  SearchResult = Data.define(:records, :truncated)

  # 取得先の呼び出しの失敗。ApiError なので、そのままにすれば EX のエラーコードで返る。
  # message はエラーの記録に残るので、検索語や URL のクエリを入れない（7.6）
  class Error < ApiError; end

  class RequestFailed < Error
    def initialize(message = nil) = super(:book_source_failed, message)
  end

  # 取得先が混み合っている（HTTP 429）。待ってから再試行できるように分けている
  class RateLimited < Error
    def initialize(message = nil) = super(:book_source_busy, message)
  end

  class InvalidResponse < Error
    def initialize(message = nil) = super(:book_source_unreadable, message)
  end
end
