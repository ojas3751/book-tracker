# 本の登録の検索（要件定義書 3.1）
#   GET /api/book_search?by=title&q=...（by は title／author／isbn）
# 検索語は URL に入るが、アクセスの記録もエラーの記録も URL のクエリを残さない（7.6）
module Api
  class BookSearchesController < ApplicationController
    QUERY_MAX_LENGTH = 255

    def show
      field, query = params.expect(:by, :q)
      raise ApiError.new(:bad_request, "unknown search field") unless BookSearch::FIELDS.include?(field)

      query = query.to_s.squish
      raise ApiError.new(:invalid, "search word is too long") if query.length > QUERY_MAX_LENGTH

      result = BookSearch.new.call(field, query)
      # 「登録済み」の目印は、キャッシュに入れず、毎回ログイン中のユーザーの本棚で調べる
      registered = Current.user.user_books.joins(:book)
                          .where(books: { isbn: result.records.map(&:isbn) })
                          .pluck("books.isbn", :id).to_h

      render json: { books: result.records.map { |book| book_json(book, registered[book.isbn]) },
                     truncated: result.truncated }
    end

    private

    def book_json(book, user_book_id)
      book.to_h.slice(:isbn, :title, :sub_title, :series_name, :authors, :publisher, :book_format,
                      :sales_date_raw, :sales_date, :volume, :cover_url)
          .merge(user_book_id: user_book_id)
    end
  end
end
