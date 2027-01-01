# タグの一覧（要件定義書 3.3）。kind が store は購入場所、general は自由なタグ。追加や削除は M6
#   GET /api/tags
module Api
  class TagsController < ApplicationController
    def index
      tags = Current.user.tags.order(:kind, :sort_order, :id)

      render json: { tags: tags.map { |tag| { id: tag.id, name: tag.name, kind: tag.kind } } }
    end
  end
end
