# タイトルから、巻数と、巻数や分冊の文字を除いた名前（新規のシリーズの表示名と検索キーワード）を取り出す
# （要件定義書 3.1、3.5、3.7.5）
module TitleVolume
  # volume は1冊の巻数。分からなければ nil
  Result = Data.define(:volume, :base)

  # これより大きい数は巻数とみなさない
  MAX_VOLUME = 9999

  KANJI = "[〇一二三四五六七八九十百]+"
  # 「-」の後ろを1桁に限るのは、まとめ本の範囲（13-14）と分けるため
  SPLIT = '(?:\s*[-－‐](?:\d|[IVXⅠ-Ⅹ]+)|\s*(?:上|中|下|前編|後編)巻?)'
  # 数字の直前にあると、1冊の巻数ではないもの（全3巻、範囲の後ろ側、小数、「4/4」の後ろ側、4桁以上の数の一部）
  NOT_A_VOLUME_BEFORE = '(?<![全\d.．\-－‐〜~/／])'
  EDITION = "(?:特装版|限定版|通常版|同梱版)"
  # タイトルの後ろの版の表示。巻数はこの手前にある
  EDITION_SUFFIX = /(?:\s*[(（【\[][^()（）【】\[\]]*#{EDITION}[)）】\]]|\s+(?!\d)\S*#{EDITION}|(?<=\d)#{EDITION})\z/

  # どこにあっても巻数とわかる書き方（第3巻、3巻、(3)）。上から順に調べる
  MARKED = [
    /第\s*(?<number>\d{1,3}|#{KANJI})\s*巻/,
    /#{NOT_A_VOLUME_BEFORE}(?<number>\d{1,3})\s*巻(?![き末頭])/,
    /(?<=[\s(（])(?<number>#{KANJI})巻(?=\z|[\s)）])/,
    /[(（]\s*(?<number>\d{1,3}|#{KANJI})#{SPLIT}?\s*[)）]/
  ].freeze
  # 末尾の数字。漢数字は、言葉の一部（「統一」など）と分けるため、空白で区切られたものだけ
  TRAILING = [
    /(?:\s*巻)?\s*#{NOT_A_VOLUME_BEFORE}(?<number>\d{1,3})#{SPLIT}?巻?\z/,
    /\s巻?(?<number>#{KANJI})#{SPLIT}?巻?\z/
  ].freeze
  # 末尾の分冊の文字。言葉の一部（「坂の上の雲」など）を除かないように、区切られたものだけ
  SPLIT_SUFFIX = /(?:\s+(?:上|中|下|前編|後編)巻?|\s*[(（\[](?:上|中|下|前編|後編)巻?[)）\]]|巻[上中下]|[上下]巻)\z/

  module_function

  # volume は、取得先が分けて返した巻数。あればそれを使い、タイトルからは同じ数の書き方だけを除く
  def parse(title, sub_title: nil, volume: nil)
    text = tidy(title).sub(EDITION_SUFFIX, "")
    match = find(text, MARKED + TRAILING, volume)
    # サブタイトルの末尾の数字は、章の番号などのことがあるので見ない
    number = volume || number_of(match) || number_of(find(tidy(sub_title), MARKED, nil))

    Result.new(volume: number&.then { it if it.between?(0, MAX_VOLUME) }, base: base_of(text, match).presence || tidy(title))
  end

  def tidy(value)
    value.to_s.tr("０-９", "0-9").squish
  end

  def find(text, patterns, volume)
    patterns.each do |pattern|
      # 同じ書き方が何度も出るときは、後ろのもの
      found = text.to_enum(:scan, pattern).map { Regexp.last_match }
                  .reverse.find { |match| volume.nil? || number_of(match) == volume }
      # タイトル全体が数字だけのもの（「1984」など）は、題名とみなす
      return found if found && !(found.begin(0).zero? && found.end(0) == text.length)
    end
    nil
  end

  def number_of(match)
    return unless match

    number = match[:number]
    number.match?(/\A\d/) ? number.to_i : BookSources::Normalize.kanji_to_i(number)
  end

  # 巻数の書き方より前を名前にする（後ろは、その巻の副題のことが多い）
  def base_of(text, match)
    base = text
    if match
      base = text[0...match.begin(0)].strip
      base = text[match.end(0)..].strip if base.empty?
    end
    # 「 = 」の後ろは、図書館の記録が併記する別の表記の題名（「One piece = ワンピース」）
    base.sub(/\s+[=＝]\s+.*\z/, "").sub(SPLIT_SUFFIX, "").sub(/[\s:：,、]+\z/, "")
  end

  private_class_method :tidy, :find, :number_of, :base_of
end
