# 本棚への登録（要件定義書 3.1）
#   POST /api/user_books
module Api
  class UserBooksController < ApplicationController
    # 受け取る項目と型。型が違えば断る（文字列の "false" が true になる、などを防ぐ）
    TYPES = {
      isbn: [ String ],
      series_id: [ Integer, NilClass ],
      new_series_name: [ String, NilClass ],
      tracking: [ TrueClass, FalseClass, NilClass ],
      preferred_format: [ String, NilClass ],
      volume: [ Integer, NilClass ],
      purchase_status: [ String ],
      read_status: [ String, NilClass ],
      media_type: [ String, NilClass ],
      store_tag_id: [ Integer, NilClass ],
      tag_ids: [ Array, NilClass ]
    }.freeze

    def create
      user_book = BookRegistration.new(Current.user).call(input)

      render json: { user_book_id: user_book.id, series_id: user_book.series_id }, status: :created
    end

    private

    def input
      values = TYPES.to_h do |name, types|
        value = params[name]
        raise ApiError.new(:bad_request, "wrong type: #{name}") unless types.any? { value.is_a?(it) }

        [ name, value ]
      end
      values[:tag_ids] ||= []
      raise ApiError.new(:bad_request, "wrong type: tag_ids") unless values[:tag_ids].all?(Integer)

      BookRegistration::Input.new(**values)
    end
  end
end
