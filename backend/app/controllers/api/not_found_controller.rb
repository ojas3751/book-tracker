# /api/ の下の、どの API にも当たらない URL。ほかのエラーと同じ形の 404 を返す
module Api
  class NotFoundController < ApplicationController
    def show
      raise ApiError.new(:not_found, "no route")
    end
  end
end
