require "net/http"

module BookSources
  # 国立国会図書館サーチ（NDL サーチ）の OpenSearch（要件定義書 2.2）。応答は RSS の XML。
  # 発売予定の本の記録と、刊行後の図書館の記録が混じり、書き方が少し違う
  class Ndl
    ENDPOINT = "https://ndlsearch.ndl.go.jp/api/opensearch"
    # 1回に取れる上限。続きは取れない
    MAX_RESULTS = 500
    NAMESPACES = {
      "dc" => "http://purl.org/dc/elements/1.1/",
      "dcterms" => "http://purl.org/dc/terms/",
      "dcndl" => "http://ndl.go.jp/dcndl/terms/",
      "openSearch" => "http://a9.com/-/spec/opensearchrss/1.0/",
      "xsi" => "http://www.w3.org/2001/XMLSchema-instance"
    }.freeze
    # dcndl:ErrorISBN（誤った ISBN）は使わない
    ISBN_XPATH = "dc:identifier[@xsi:type='dcndl:ISBN' or @xsi:type='dcndl:ISBN13']"

    # http は、URI を受け取って [ステータス, 本文] を返すもの。テストで差し替える
    def initialize(http: method(:get))
      @http = http
    end

    # 本の登録の検索。dpid は付けず、図書（mediatype=books）に絞る
    def search(title: nil, author: nil, isbn: nil)
      conditions = { title:, creator: author, isbn: }.compact_blank
      raise ArgumentError, "検索の条件がありません" if conditions.empty?

      uri = URI(ENDPOINT)
      uri.query = URI.encode_www_form(conditions.merge(mediatype: "books", cnt: MAX_RESULTS))
      status, body = @http.call(uri)
      raise RateLimited, "NDL: HTTP 429" if status == 429
      raise RequestFailed, "NDL: HTTP #{status}" unless status == 200

      parse(body)
    end

    private

    def get(uri)
      # 自動の再送はしない（429 を招くため。再試行は呼ぶ側で間を空けて行う）
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 30,
                                                     write_timeout: 10, max_retries: 0) do |http|
        http.get(uri.request_uri)
      end
      [ response.code.to_i, response.body.to_s.force_encoding(Encoding::UTF_8) ]
    rescue Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, Net::ProtocolError, Zlib::Error => e
      # 例外の文や原因には URL（検索語）が入ることがあるので、種類だけを残す（7.6）
      raise RequestFailed.new("NDL: #{e.class.name}"), cause: nil
    end

    def parse(body)
      channel = Nokogiri::XML(body) { |config| config.strict.nonet }.at_xpath("/rss/channel")
      raise InvalidResponse, "NDL: RSS の形ではない" unless channel

      items = channel.xpath("item")
      total = channel.at_xpath("openSearch:totalResults", NAMESPACES)&.text.to_i
      SearchResult.new(records: items.filter_map { |item| record(item) }, truncated: total > items.size)
    rescue Nokogiri::XML::SyntaxError
      # 例外の文には応答の中身が入るので残さない
      raise InvalidResponse.new("NDL: XML を読めない"), cause: nil
    end

    def record(item)
      title = Normalize.title(text(item, "dc:title"))
      return unless title

      issued = text(item, "dcterms:issued")
      volume = text(item, "dcndl:volume")
      Record.new(
        source: "ndl",
        title: Normalize.title_with_volume(title, volume),
        isbn: item.xpath(ISBN_XPATH, NAMESPACES).filter_map { |node| Isbn.parse(node.text) }.first,
        sub_title: Normalize.title(text(item, "dcndl:volumeTitle")),
        series_name: Normalize.series_name(text(item, "dcndl:seriesTitle")),
        authors: Normalize.names(texts(item, "dc:creator")),
        title_kana: Normalize.title(text(item, "dcndl:titleTranscription")),
        author_kana: Normalize.names(texts(item, "dcndl:creatorTranscription")),
        publisher: texts(item, "dc:publisher").filter_map { |name| Normalize.label(name) }.uniq.join("/"),
        sales_date_raw: issued,
        sales_date: Normalize.sales_date(issued),
        volume: Normalize.volume(volume)
      )
    end

    def text(item, name)
      item.at_xpath(name, NAMESPACES)&.text&.strip.presence
    end

    def texts(item, name)
      item.xpath(name, NAMESPACES).map(&:text)
    end
  end
end
