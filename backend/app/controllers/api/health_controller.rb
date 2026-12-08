# 画面から Rails と DB につながっているかを確かめるための API。
# Rails 標準の /up は Rails が起動しているかだけを見るので、こちらは DB まで確かめる。
module Api
  class HealthController < ApplicationController
    # AWS に載せるスクリプトからも、ログインせずに確かめられるようにする。返すのは ok かどうかだけ
    allow_unauthenticated_access
    def show
      ActiveRecord::Base.connection.select_value("SELECT 1")
      render json: { status: "ok", database: "ok" }
    rescue ActiveRecord::ActiveRecordError
      render json: { status: "error", database: "unavailable" }, status: :service_unavailable
    end
  end
end
