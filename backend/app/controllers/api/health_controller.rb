# 画面から Rails と DB につながっているかを確かめるための API。
# Rails 標準の /up は Rails が起動しているかだけを見るので、こちらは DB まで確かめる。
# DB につながらなければ、ほかの API と同じ形のエラー（DB-01、503）を返す
module Api
  class HealthController < ApplicationController
    # AWS に載せるスクリプトからも、ログインせずに確かめられるようにする。返すのは ok かどうかだけ
    allow_unauthenticated_access

    def show
      ActiveRecord::Base.connection.select_value("SELECT 1")
      render json: { status: "ok", database: "ok" }
    rescue ActiveRecord::ActiveRecordError => e
      raise ApiError.new(:db_unavailable, e.class.name)
    end
  end
end
