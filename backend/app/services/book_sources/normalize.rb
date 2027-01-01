module BookSources
  # 取得先ごと、記録ごとに違う書き方をそろえる（要件定義書 2.2、3.7.6）
  module Normalize
    KANJI_DIGITS = %w[〇 一 二 三 四 五 六 七 八 九].each.with_index.to_h.freeze
    KANJI_NUMBER = "[〇一二三四五六七八九十百]+"
    # 番号のすぐ後ろに付く分冊の印（「4-1」「4-I」「4上」）。「-」の後ろを1桁に限るのは、
    # まとめ本の範囲（13-14）と分けるため
    SPLIT_MARK = '(?:-(?:\d|[IVX]+)|-?(?:上|中|下|前編|後編)巻?)'
    # 巻数のあとに続いてよいもの。これ以外（13-14-15、40億 など）は、1冊の巻数ではないとみなす
    VOLUME_END = '(?=\z|\s|[(\[/:]|巻)'
    VOLUME_PREFIX = /\A(巻|第|vol\.?)\s*/i
    # 上旬・中旬・下旬の仮の日（3.7.6）
    PARTS_OF_MONTH = { "上旬" => 5, "中旬" => 15, "下旬" => 25 }.freeze

    module_function

    # タイトル。全角の英数字と空白だけを半角にする（記号は題名の一部なので変えない）
    def title(value)
      value.to_s.tr("Ａ-Ｚａ-ｚ０-９　", "A-Za-z0-9 ").squish.presence
    end

    # レーベル名と出版社
    def label(value)
      value.to_s.unicode_normalize(:nfkc).squish.presence
    end

    # 取得先のシリーズ名の欄（レーベル名）。「○○文庫 ; 7」の「;」より後ろは通し番号なので除く
    def series_name(value)
      label(value)&.split(";")&.first.to_s.strip.presence
    end

    # 著者名の一覧。「尾田, 栄一郎, 1975-」「尾田/栄一郎」のような名前は「尾田 栄一郎」にそろえ、
    # 複数の著者は「/」でつなぐ
    def names(values)
      values.filter_map { |value| name(value) }.uniq.join("/").presence
    end

    def name(value)
      text = value.to_s.unicode_normalize(:nfkc).strip
      text = text[1..-2] if text.start_with?("[") && text.end_with?("]")
      text.sub(/,\s*\d{4}\??\s*-\s*(\d{4}\??)?\z/, "").tr(",/", "  ").squish.presence
    end

    # 比較用の日付。読めなければ nil。月や日が無い・おかしいときは 1 にする
    def sales_date(value)
      text = value.to_s.unicode_normalize(:nfkc)
      match = text.match(%r{(?<year>\d{4})(?:\s*[.\-/年]\s*(?<month>\d{1,2})(?!\d)(?:\s*[.\-/月]\s*(?<day>\d{1,2})(?!\d))?)?})
      return unless match

      year = match[:year].to_i
      month = match[:month].to_i
      month = 1 unless month.between?(1, 12)
      day = match[:day]&.to_i || PARTS_OF_MONTH.find { |word, _| text.include?(word) }&.last || 1
      day = 1 unless Date.valid_date?(year, month, day)
      Date.new(year, month, day)
    end

    # 取得先が分けて返す巻数（「巻116」「巻一」「巻2 (副題)」「4-1」）。数にできなければ nil。
    # 「上」「下」だけのときも nil（何巻目の上下かが分からないので、順序の値は入れない。3.7.5）
    def volume(value)
      text = unbracket(value.to_s.unicode_normalize(:nfkc).strip.sub(VOLUME_PREFIX, ""))
      number = text[/\A(\d+|#{KANJI_NUMBER})#{SPLIT_MARK}?#{VOLUME_END}/, 1]
      return unless number

      number.match?(/\A\d/) ? number.to_i : kanji_to_i(number)
    end

    # 分冊は、取得先のタイトルが同じで区別できない。巻の欄が単なる番号（副題付きを含む）でなければ、
    # その文字をタイトルの後ろに付ける
    def title_with_volume(title, value)
      mark = value.to_s.unicode_normalize(:nfkc).squish.sub(/\A[:; ]+/, "")
      return title if mark.empty? || plain_number?(mark)
      return title if title.end_with?(" #{mark}", "(#{mark})", "（#{mark}）")

      "#{title} #{mark}"
    end

    def plain_number?(text)
      unbracket(text.sub(VOLUME_PREFIX, "")).match?(/\A(\d+|#{KANJI_NUMBER})\s*巻?\s*(\(.*\))?\z/)
    end
    private_class_method :plain_number?

    # 「[2]」は、図書館の目録で、本に無い情報を補ったときの書き方。番号として読む
    def unbracket(text)
      text.sub(/\A\[(\d+|#{KANJI_NUMBER})\]/, '\1')
    end
    private_class_method :unbracket

    def kanji_to_i(text)
      # 十・百が無ければ、数字を並べた形（一二 = 12）
      return text.each_char.map { |char| KANJI_DIGITS.fetch(char) }.join.to_i unless text.match?(/[十百]/)

      total = 0
      digit = 0
      text.each_char do |char|
        case char
        when "十" then total += [ digit, 1 ].max * 10
        when "百" then total += [ digit, 1 ].max * 100
        else
          digit = KANJI_DIGITS.fetch(char)
          next
        end
        digit = 0
      end
      total + digit
    end
  end
end
