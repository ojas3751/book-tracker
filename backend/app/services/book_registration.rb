# 取得先の本を本棚に登録する（要件定義書 3.1）。画面からは ISBN とユーザーが入れた値だけを受け取り、
# 書誌情報は取得先の応答から入れる
class BookRegistration
  # series_id（既存のシリーズ）と new_series_name（新規に作る）は、どちらか一方か、どちらも nil（シリーズなし）。
  # tracking と preferred_format が nil のときは、既存のシリーズは変えず、新規は初期値にする
  Input = Data.define(:isbn, :series_id, :new_series_name, :tracking, :preferred_format, :volume,
                      :purchase_status, :read_status, :media_type, :store_tag_id, :tag_ids)

  def initialize(user)
    @user = user
  end

  # 作った UserBook を返す
  def call(input)
    raise ApiError.new(:invalid, "both series_id and new_series_name") if input.series_id && input.new_series_name

    isbn = Isbn.parse(input.isbn) || raise(ApiError.new(:invalid, "isbn の形ではない"))
    book = Book.visible_to(@user).find_by(isbn: isbn)
    raise ApiError.new(:already_registered) if book && @user.user_books.exists?(book: book)

    # 取得先の呼び出しは、トランザクションの外でする
    record = fetch(isbn) unless book

    UserBook.transaction do
      book ||= Book.create!(record.to_h.except(:volume))
      register(book, record, input)
    end
  rescue ActiveRecord::RecordNotUnique
    # 同じ本の登録が同時に届いたとき（ボタンの二度押しなど）
    raise ApiError.new(:already_registered), cause: nil
  rescue ActiveRecord::RecordInvalid
    # 取得先の応答を待つ間に同じ本の登録が終わると、本の ISBN の重複の検査で先に止まる
    raise ApiError.new(:already_registered), cause: nil if @user.user_books.joins(:book).exists?(books: { isbn: isbn })

    raise
  end

  private

  def fetch(isbn)
    BookSearch.new.call("isbn", isbn).records.first || raise(ApiError.new(:not_found, "book not found in source"))
  end

  def register(book, record, input)
    series = resolve_series(book, record, input)
    user_book = @user.user_books.create!(
      book: book,
      series: series,
      # 巻数は、シリーズに入れる本だけが持つ
      volume: (input.volume if series),
      purchase_status: input.purchase_status,
      read_status: input.read_status,
      media_type: input.media_type,
      store_tag: store_tag(input.store_tag_id)
    )
    general_tags(input.tag_ids).each { |tag| user_book.user_book_tags.create!(tag: tag) }
    settle_candidates(book)
    user_book
  end

  def resolve_series(book, record, input)
    changes = { tracking: input.tracking, preferred_format: input.preferred_format }.compact

    if input.series_id
      series = @user.series.find(input.series_id)
      # 入力欄で変えた「新刊を追う」「追う判型」は、シリーズの設定として保存する
      series.update!(changes) if changes.any?
      series
    elsif input.new_series_name
      create_series(book, record, input, changes)
    end
  end

  # 表示名はユーザーが入れたもの。ほかは最初の1冊の書誌情報から入れる（3.5）。
  # タイトルから除く巻数は、ユーザーが入れた値ではなく取得先の値を基準にする（打ち替えても検索キーワードが変わらないように）
  def create_series(book, record, input, changes)
    title = TitleVolume.parse(book.title, sub_title: book.sub_title, volume: record&.volume)
    kana = TitleVolume.parse(book.title_kana, volume: record&.volume).base if book.title_kana

    @user.series.create!({
      name: input.new_series_name.squish,
      name_kana: kana,
      search_keyword: title.base,
      author_key: book.authors,
      preferred_format: RegistrationDraft.preferred_format_for(book),
      tracking: true
    }.merge(changes))
  end

  def store_tag(id)
    return unless id

    @user.tags.kind_store.find_by(id: id) || raise(ApiError.new(:invalid, "unknown store tag"))
  end

  def general_tags(ids)
    tags = @user.tags.kind_general.where(id: ids).to_a
    raise ApiError.new(:invalid, "unknown tag") if tags.size != ids.uniq.size

    tags
  end

  # 新刊候補にある本を登録したら、候補は「本棚に追加した」にする（3.1）。対象外にしていた候補も同じ
  # （対象外一覧に、本棚にある本が残らないように）
  def settle_candidates(book)
    @user.release_candidates.where(book: book).find_each do |candidate|
      candidate.update!(state: :added, dismiss_reason: nil, dismissed_at: nil)
    end
  end
end
