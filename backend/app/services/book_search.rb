# 本の登録の検索（要件定義書 3.1）。取得先を呼び、結果を ISBN ごとに1件にまとめて、発売日の新しい順にする。
# 検索語はエラーの記録に残さないので、例外の文に入れない（7.6）
class BookSearch
  FIELDS = %w[title author isbn].freeze
  # 同じ検索語の結果をメモリに残す時間（4.8）。結果は公開されている書誌情報なので、ユーザーで分けない
  CACHE_TTL = 10.minutes
  CACHE = ActiveSupport::Cache::MemoryStore.new
  # 取得先が混み合っている（429）ときに、待つ秒数。この回数だけ呼び直す
  RETRY_WAITS = [ 3, 6 ].freeze
  # 呼び始めから、この秒数を超える待ち方はしない。最後の呼び出しの時間切れ（30秒）を足しても、
  # nginx の中継の待ち時間（60秒）に収まるようにする
  RETRY_DEADLINE = 15

  def initialize(source: BookSources.current, sleeper: ->(seconds) { sleep(seconds) },
                 clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
    @source = source
    @sleeper = sleeper
    @clock = clock
  end

  # field は FIELDS のどれか。BookSources::SearchResult を返す
  def call(field, query)
    query = field == "isbn" ? parse_isbn(query) : query
    CACHE.fetch([ @source.class.name, field, query ], expires_in: CACHE_TTL) do
      result = fetch(field, query)
      BookSources::SearchResult.new(records: arrange(result.records, field, query), truncated: result.truncated)
    end
  end

  private

  def parse_isbn(value)
    Isbn.parse(value) || raise(ApiError.new(:invalid, "isbn の形ではない"))
  end

  def fetch(field, query)
    started = @clock.call
    waits = RETRY_WAITS.dup
    begin
      @source.search(field.to_sym => query)
    rescue BookSources::RateLimited
      wait = waits.shift
      raise unless wait && @clock.call - started + wait < RETRY_DEADLINE

      @sleeper.call(wait)
      retry
    end
  end

  def arrange(records, field, query)
    # ISBN の無い結果は出さない（登録済みかを判定できないため）
    records = records.select(&:isbn)
    # ISBN の検索では、ほかの ISBN の記録も返るので、一致するものだけを使う（2.2）
    records = records.select { |record| record.isbn == query } if field == "isbn"

    books = records.group_by(&:isbn).values.map { |same| merge(same) }
    books.sort_by { |book| [ -(book.sales_date&.jd || 0), book.title, book.isbn ] }
  end

  # 同じ ISBN の記録（発売予定の本の記録と、図書館の記録など）を1件にまとめる。
  # 取得先が返す順番で結果が変わらないように、項目の多い記録から順に使い、無い項目をほかの記録で補う。
  # タイトルは、いちばん長いもの（レーベル名や巻数が入っている）を使う
  def merge(records)
    ranked = records.sort_by { |record| [ -record.to_h.values.compact.size, -record.title.length, record.title ] }
    values = ranked.map(&:to_h).reduce { |merged, other| merged.merge(other) { |_, a, b| a.nil? ? b : a } }
    titled = ranked.max_by { |record| record.title.length }
    # 発売日は、日まで分かる記録を使う。無ければ、いちばん古いもの（増刷の日付を避ける）
    dated = ranked.select(&:sales_date).min_by { |record| [ day_known?(record) ? 0 : 1, record.sales_date ] }

    BookSources::Record.new(**values.merge(
      title: titled.title, title_kana: titled.title_kana || values[:title_kana],
      sales_date: dated&.sales_date, sales_date_raw: dated ? dated.sales_date_raw : values[:sales_date_raw]
    ))
  end

  def day_known?(record)
    record.sales_date_raw.to_s.match?(/\A\d{4}-\d{1,2}-\d{1,2}/)
  end
end
