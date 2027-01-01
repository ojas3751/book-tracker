module BookSources
  # テスト、CI、画面の開発で使う偽の取得先。外を呼ばず、決まった架空の本を返す。
  # source は、そのまま登録できるように "ndl" にする
  class Fake
    # この語で検索すると失敗する（エラーの表示を確かめるため）
    FAILURE_KEYWORD = "エラーを起こす"
    BUSY_KEYWORD = "混雑を起こす"

    def self.book(isbn, title, volume: nil, series_name: "架空コミックス", authors: "架空 花子",
                  sales_date: Date.new(2026, 4, 3), **attrs)
      Record.new(source: "ndl", isbn:, title:, volume:, series_name:, authors:, publisher: "架空出版",
                 sales_date_raw: sales_date.iso8601, sales_date:, **attrs)
    end
    private_class_method :book

    BOOKS = [
      book("9789999000011", "星降る図書室 1", sales_date: Date.new(2025, 4, 4)),
      book("9789999000028", "星降る図書室 2", sales_date: Date.new(2025, 10, 3)),
      book("9789999000035", "星降る図書室 3"),
      book("9789999000042", "星降る図書室 3 特装版"),
      # 発売予定
      book("9789999000059", "星降る図書室 4", sales_date: Date.new(2030, 1, 4)),
      # 同じ ISBN の別の記録（図書館の記録のように、巻数が分かれている）
      book("9789999000011", "星降る図書室", volume: 1, sales_date: Date.new(2025, 4, 1), sales_date_raw: "2025.4"),
      # ISBN の無い記録
      book(nil, "星降る図書室 公式ガイド"),
      book("9789999000066", "星降る図書室 小説版", series_name: "架空文庫", authors: "架空 花子/見本 太郎",
                                                  book_format: "bunko"),
      # レーベル名の無い本
      book("9789999000073", "海辺の時計店", series_name: nil, authors: "見本 太郎", book_format: "tankobon")
    ].freeze

    def search(title: nil, author: nil, isbn: nil)
      raise ArgumentError, "検索の条件がありません" if [ title, author, isbn ].all?(&:blank?)
      raise RequestFailed, "fake: 失敗" if [ title, author ].include?(FAILURE_KEYWORD)
      raise RateLimited, "fake: 混雑" if [ title, author ].include?(BUSY_KEYWORD)

      records = BOOKS.select do |record|
        (title.blank? || squash(record.title).include?(squash(title))) &&
          (author.blank? || squash(record.authors).include?(squash(author))) &&
          (isbn.blank? || (record.isbn && record.isbn == Isbn.parse(isbn)))
      end
      SearchResult.new(records:, truncated: false)
    end

    private

    def squash(value)
      value.to_s.gsub(/\s/, "").downcase
    end
  end
end
