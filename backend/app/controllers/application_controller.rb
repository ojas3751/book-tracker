class ApplicationController < ActionController::API
  include ActionController::Cookies
  include ErrorHandling
  # 送り元の確認を、ログインの確認より先に行う
  include OriginCheck
  include Authentication
end
