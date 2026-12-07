# アクセスの記録を残さない（要件定義書 6.2、7.6）。
# Rails が1回のリクエストごとに書く「Processing by ...」「Completed 200 OK ...」「Redirected to ...」を止める。
# 「Started GET ... for <IP>」は config/application.rb でミドルウェアごと外している
Rails.application.config.after_initialize do
  # まだ読み込まれていないことがあるので、読み込んでから外す（読み込まれたときに記録の仕組みに加わるため）
  require "action_controller/log_subscriber"
  require "action_dispatch/log_subscriber"

  ActionController::LogSubscriber.detach_from :action_controller
  ActionDispatch::LogSubscriber.detach_from :action_dispatch
end
