module BookSources
  # 取得先ごと、記録ごとに違う書き方をそろえる（要件定義書 2.2、3.7.6）
  module Normalize
    # 上中下と前後編は、順序の値にする（3.7.5）
    ORDER_WORDS = { "上" => 1, "中" => 2, "下" => 3, "前編" => 1, "後編" => 2 }.freeze
    KANJI_DIGITS = %w[一 二 三 四 五 六 七 八 九].each.with_index(1).to_h.freeze
    # 巻数のあとに続いてよいもの。これ以外（13-14-15、40億 など）は、1冊の巻数ではないとみなす
    VOLUME_END = '(?=\z|\s|[(\[/:]|巻)'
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

    # 取得先が分けて返す巻数（「巻116」「巻一」「巻2 (副題)」「上」）。数にできなければ nil
    def volume(value)
      text = value.to_s.unicode_normalize(:nfkc).strip.sub(/\A(巻|第|vol\.?)\s*/i, "")
      word = ORDER_WORDS.keys.find { |key| text.match?(/\A#{key}#{VOLUME_END}/) }
      return ORDER_WORDS[word] if word

      number = text[/\A(\d+|[一二三四五六七八九十百]+)#{VOLUME_END}/, 1]
      return unless number

      number.match?(/\A\d/) ? number.to_i : kanji_to_i(number)
    end

    def kanji_to_i(text)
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
    private_class_method :kanji_to_i
  end
end
