# 登録内容の入力欄を開くときに要る情報（要件定義書 3.1）
#   GET /api/registration_draft?isbn=...
module Api
  class RegistrationDraftsController < ApplicationController
    BOOK_KEYS = %i[isbn title sub_title series_name authors publisher book_format sales_date_raw sales_date].freeze

    def show
      draft = RegistrationDraft.new(Current.user).call(params.expect(:isbn).to_s)

      render json: {
        book: BOOK_KEYS.index_with { draft.book.public_send(it) },
        user_book_id: draft.user_book_id,
        initial: {
          series_choice: draft.series_choice,
          series_id: draft.series_id,
          new_series_name: draft.new_series_name,
          volume: draft.volume,
          preferred_format: draft.preferred_format,
          tracking: draft.tracking
        },
        series: draft.series.map { series_json(it, draft.last_purchases[it.id]) }
      }
    end

    private

    def series_json(series, last_purchase)
      { id: series.id, name: series.name, preferred_format: series.preferred_format, tracking: series.tracking,
        last_purchase: last_purchase }
    end
  end
end
