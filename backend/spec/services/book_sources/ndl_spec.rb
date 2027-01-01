require "rails_helper"

RSpec.describe BookSources::Ndl do
  let(:requested) { [] }
  let(:xml) { file_fixture("ndl_opensearch.xml").read }

  def adapter(status: 200, body: xml)
    described_class.new(http: lambda { |uri|
      requested << uri
      [ status, body ]
    })
  end

  def query
    URI.decode_www_form(requested.last.query).to_h
  end

  describe "呼び方（2.2）" do
    it "図書に絞って500件まで取り、dpid は付けない" do
      adapter.search(title: "星降る図書室")
      expect(requested.last.to_s).to start_with("https://ndlsearch.ndl.go.jp/api/opensearch?")
      expect(query).to eq("title" => "星降る図書室", "mediatype" => "books", "cnt" => "500")
    end

    it "著者は creator、ISBN は isbn で渡す" do
      adapter.search(author: "架空花子")
      expect(query).to include("creator" => "架空花子")
      expect(query).not_to include("title", "isbn")

      adapter.search(isbn: "9789999000011")
      expect(query).to include("isbn" => "9789999000011")
    end

    it "条件が無ければ呼ばない" do
      expect { adapter.search(title: " ") }.to raise_error(ArgumentError)
      expect(requested).to be_empty
    end
  end

  describe "応答を共通の形に直す" do
    let(:records) { adapter.search(title: "x").records }

    it "発売予定の本の記録を読む" do
      expect(records[0].to_h).to include(
        source: "ndl", isbn: "9789999000011", title: "星降る図書室 35", title_kana: "ホシフルトショシツ",
        authors: "架空 花子", series_name: "架空コミックス", publisher: "架空出版", volume: nil,
        sales_date_raw: "2027-01-04", sales_date: Date.new(2027, 1, 4),
        book_format: nil, cover_url: nil, item_url: nil
      )
    end

    it "図書館の記録を読み、書き方をそろえる" do
      expect(records[1].to_h).to include(
        isbn: "9784088725093", title: "Star Library！", sub_title: "はじまり", volume: 1,
        authors: "架空 花子/見本 太郎", author_kana: "カクウ ハナコ", series_name: "架空コミックス KAKU",
        sales_date_raw: "１９９７．１２", sales_date: Date.new(1997, 12, 1)
      )
    end

    it "分冊は、タイトルの後ろに巻の欄の文字を付けて区別する" do
      items = [ "上", "4-1" ].map do |volume|
        "<item><dc:title>架空の冒険</dc:title><dcndl:volume>#{volume}</dcndl:volume>" \
          "<dcndl:seriesTitle>架空文庫 ; 7</dcndl:seriesTitle></item>"
      end
      body = xml.sub(%r{<item>.*</item>}m, items.join)
      split = adapter(body:).search(title: "x").records

      expect(split.map(&:title)).to eq [ "架空の冒険 上", "架空の冒険 4-1" ]
      expect(split.map(&:volume)).to eq [ nil, 4 ]
      expect(split.map(&:series_name).uniq).to eq [ "架空文庫" ]
    end

    it "使えない ISBN は無いものとして扱う" do
      expect(records[2].to_h).to include(isbn: nil, authors: nil, volume: nil, sales_date: Date.new(1997, 1, 1))
    end

    it "タイトルの無い記録は捨てる" do
      expect(records.size).to eq 3
    end

    it "件数の上限で一部しか取れなかったときは truncated にする" do
      expect(adapter.search(title: "x").truncated).to be false
      body = xml.sub("<openSearch:totalResults>4<", "<openSearch:totalResults>945<")
      expect(adapter(body:).search(title: "x").truncated).to be true
    end

    it "長すぎる値は255文字に切る" do
      body = xml.sub("<dc:title>星降る図書室 35</dc:title>", "<dc:title>#{'星' * 300}</dc:title>")
      expect(adapter(body:).search(title: "x").records[0].title.length).to eq 255
    end
  end

  describe "失敗（7.6）" do
    def failure(adapter, **conditions)
      adapter.search(**conditions)
      nil
    rescue BookSources::Error => e
      e
    end

    it "429 は混雑、ほかの 200 以外は失敗にする" do
      expect(failure(adapter(status: 429), title: "x")).to be_a(BookSources::RateLimited)
      expect(failure(adapter(status: 500), title: "x")).to be_a(BookSources::RequestFailed)
    end

    it "読めない応答は、中身を残さずに失敗にする" do
      [ "<rss><channel>壊れた秘密の検索語", "<html></html>", "" ].each do |body|
        error = failure(adapter(body:), title: "秘密の検索語")
        expect(error).to be_a(BookSources::InvalidResponse)
        expect(error.message).not_to include("秘密の検索語")
        expect(error.cause).to be_nil
      end
    end

    it "つながらないときは、検索語の入らない失敗にする" do
      [ Net::ReadTimeout, Net::OpenTimeout, SocketError, Errno::ECONNRESET, OpenSSL::SSL::SSLError ].each do |klass|
        allow(Net::HTTP).to receive(:start).and_raise(klass, "GET /api/opensearch?title=secret")
        error = failure(described_class.new, title: "secret")
        expect(error).to be_a(BookSources::RequestFailed)
        expect(error.message).not_to include("secret")
        expect(error.cause).to be_nil
      end
    end
  end
end
