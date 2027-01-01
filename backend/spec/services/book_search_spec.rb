require "rails_helper"

RSpec.describe BookSearch do
  # 決まった応答を順に返す偽の取得先。例外を入れると、その回はそれを投げる
  class StubSource
    attr_reader :calls

    def initialize(*responses)
      @responses = responses
      @calls = []
    end

    def search(**conditions)
      @calls << conditions
      response = @responses.size > 1 ? @responses.shift : @responses.first
      raise response if response.is_a?(Exception)

      response
    end
  end

  def record(isbn, title, **attrs)
    BookSources::Record.new(source: "ndl", isbn:, title:, **attrs)
  end

  def result(*records, truncated: false)
    BookSources::SearchResult.new(records:, truncated:)
  end

  let(:waits) { [] }
  let(:time) { [ 0 ] }

  def search(source)
    described_class.new(source:, sleeper: ->(seconds) { waits << seconds }, clock: -> { time.first })
  end

  before { described_class::CACHE.clear }

  it "同じ ISBN の記録を1件にまとめ、返る順番が違っても同じ結果にする" do
    short = record("9789999000011", "架空の冒険", authors: "架空 花子", volume: 3,
                                                  sales_date_raw: "2025.4", sales_date: Date.new(2025, 4, 1))
    long = record("9789999000011", "架空の冒険 : 架空文庫版 3", series_name: "架空文庫",
                                                             sales_date_raw: "2025-04-04", sales_date: Date.new(2025, 4, 4))

    [ [ short, long ], [ long, short ] ].each do |records|
      described_class::CACHE.clear
      books = search(StubSource.new(result(*records))).call("title", "架空").records

      expect(books.size).to eq 1
      expect(books.first.to_h).to include(
        title: "架空の冒険 : 架空文庫版 3", series_name: "架空文庫", authors: "架空 花子", volume: 3,
        sales_date_raw: "2025-04-04", sales_date: Date.new(2025, 4, 4)
      )
    end
  end

  it "日まで分かる記録が無ければ、増刷ではなく古い方の発売日を使う" do
    reprint = record("9789999000011", "架空の本", sales_date_raw: "2016.12 (第2刷)", sales_date: Date.new(2016, 12, 1))
    first = record("9789999000011", "架空の本", sales_date_raw: "2014.12", sales_date: Date.new(2014, 12, 1))

    book = search(StubSource.new(result(reprint, first))).call("title", "架空").records.first
    expect(book.sales_date_raw).to eq "2014.12"
  end

  it "ISBN の無い結果は出さず、発売日の新しい順に並べる（日付の無いものは最後）" do
    source = StubSource.new(result(
      record("9789999000011", "古い本", sales_date: Date.new(2000, 1, 1)),
      record(nil, "ISBN の無い本", sales_date: Date.new(2030, 1, 1)),
      record("9789999000028", "日付の無い本"),
      record("9789999000035", "新しい本", sales_date: Date.new(2026, 1, 1))
    ))

    expect(search(source).call("title", "本").records.map(&:title)).to eq %w[新しい本 古い本 日付の無い本]
  end

  it "ISBN の検索は13桁にそろえて呼び、一致する記録だけを返す" do
    source = StubSource.new(result(record("9784088725093", "1巻"), record("9784088725444", "2巻")))
    books = search(source).call("isbn", "4-08-872509-3").records

    expect(source.calls).to eq [ { isbn: "9784088725093" } ]
    expect(books.map(&:title)).to eq %w[1巻]
  end

  it "ISBN の形でなければ、取得先を呼ばない" do
    source = StubSource.new(result)
    expect { search(source).call("isbn", "12345") }.to raise_error(ApiError) { |e| expect(e.kind).to eq :invalid }
    expect(source.calls).to be_empty
  end

  it "取得先が一部しか返さなかったことを伝える" do
    expect(search(StubSource.new(result(truncated: true))).call("title", "架空").truncated).to be true
  end

  it "同じ検索は、決まった時間の間は呼び直さない" do
    source = StubSource.new(result(record("9789999000011", "架空の本")))
    2.times { search(source).call("title", "架空") }
    expect(source.calls.size).to eq 1

    search(source).call("author", "架空")
    expect(source.calls.size).to eq 2

    travel(described_class::CACHE_TTL + 1.second) { search(source).call("title", "架空") }
    expect(source.calls.size).to eq 3
  end

  describe "429 の再試行" do
    let(:busy) { BookSources::RateLimited.new("stub") }

    it "間を空けて呼び直す" do
      source = StubSource.new(busy, busy, result(record("9789999000011", "架空の本")))

      expect(search(source).call("title", "架空").records.size).to eq 1
      expect(waits).to eq [ 3, 6 ]
    end

    it "回数を超えたら失敗にし、結果は残さない" do
      source = StubSource.new(busy)

      expect { search(source).call("title", "架空") }.to raise_error(BookSources::RateLimited)
      expect(source.calls.size).to eq 3
      expect { search(source).call("title", "架空") }.to raise_error(BookSources::RateLimited)
      expect(source.calls.size).to eq 6
    end

    it "時間がかかっていたら呼び直さない" do
      source = StubSource.new(busy)
      clock = [ 0, 13 ]
      searcher = described_class.new(source:, sleeper: ->(seconds) { waits << seconds }, clock: -> { clock.shift })

      expect { searcher.call("title", "架空") }.to raise_error(BookSources::RateLimited)
      expect(waits).to be_empty
      expect(source.calls.size).to eq 1
    end

    it "429 のほかの失敗は呼び直さない" do
      source = StubSource.new(BookSources::RequestFailed.new("stub"))

      expect { search(source).call("title", "架空") }.to raise_error(BookSources::RequestFailed)
      expect(source.calls.size).to eq 1
    end
  end
end
