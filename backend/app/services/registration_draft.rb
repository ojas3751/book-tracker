# 登録内容の入力欄を開くときに要る情報（要件定義書 3.1 の初期値の表、3.2、3.5）
class RegistrationDraft
  # book は表示に使う書誌データ。series_choice は existing（series_id のシリーズ）、new（新規に作る）、none（なし）
  Result = Data.define(:book, :user_book_id, :series_choice, :series_id, :new_series_name, :volume,
                       :preferred_format, :tracking, :series, :last_purchases)

  # 追う判型の初期値。判型が分からなければ comic（3.5）
  def self.preferred_format_for(book)
    book.book_format.presence || "comic"
  end

  def initialize(user)
    @user = user
  end

  def call(isbn)
    # 巻数は書誌データの表に持たないので、登録済みの本でも取得先を呼ぶ（直前の検索の結果が残っていれば呼ばない）
    record = BookSearch.new.call("isbn", isbn).records.first || raise(ApiError.new(:not_found, "book not found in source"))
    # 登録すると使われる書誌データを見せる
    book = Book.visible_to(@user).find_by(isbn: record.isbn) || record
    title = TitleVolume.parse(book.title, sub_title: book.sub_title, volume: record.volume)
    series = @user.series.order(:name, :id).to_a
    matched = match(series, book)

    Result.new(
      book:,
      user_book_id: book.is_a?(Book) ? @user.user_books.where(book: book).pick(:id) : nil,
      series_choice: if matched then "existing" else title.volume ? "new" : "none" end,
      series_id: matched&.id,
      new_series_name: title.base,
      volume: title.volume,
      preferred_format: self.class.preferred_format_for(book),
      tracking: true,
      series:,
      last_purchases:
    )
  end

  private

  # タイトルに表示名か検索キーワードが含まれ、追う判型も合うシリーズ。いくつもあれば、一致が長いもの
  def match(series, book)
    title = squash(book.title)
    candidates = series.filter_map do |one|
      next unless format_matches?(one, book)

      length = [ one.name, one.search_keyword ].map { squash(it) }
                                               .select { it.present? && title.include?(it) }.map(&:length).max
      [ one, length ] if length
    end
    candidates.max_by { |one, length| [ length, one.id ] }&.first
  end

  def format_matches?(series, book)
    series.preferred_format_any? || book.book_format.blank? || series.preferred_format == book.book_format
  end

  # 全角と半角、大文字と小文字をそろえ、空白と記号を除く（3.7.3 の正規化と同じ考え方）
  def squash(value)
    value.to_s.unicode_normalize(:nfkc).downcase.gsub(/[\s\p{P}\p{S}]/, "")
  end

  # シリーズごとの、最後に登録した購入済みの本の [媒体, 購入場所]（3.2）
  def last_purchases
    @user.user_books.purchase_status_purchased.where.not(series_id: nil).order(:created_at, :id)
         .pluck(:series_id, :media_type, :store_tag_id)
         .to_h { |series_id, media_type, store_tag_id| [ series_id, { media_type:, store_tag_id: } ] }
  end
end
