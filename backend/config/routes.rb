Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # 画面から呼ぶ API は /api/ の下に置く。本番では nginx が /api/ を Rails に中継する（要件定義書 7.3）
  namespace :api do
    get "health" => "health#show"

    # ログイン（POST）、ログイン中のユーザー（GET）、ログアウト（DELETE）
    resource :session, only: %i[show create destroy]

    # 本の登録の検索（取得先を呼ぶ）
    resource :book_search, only: :show

    # 本の登録：入力欄の初期値、タグと購入場所の一覧、本棚への登録
    resource :registration_draft, only: :show
    resources :tags, only: :index
    resources :user_books, only: :create

    # どの API にも当たらない URL は、ほかのエラーと同じ形の 404 にする。必ず最後に書く
    match "*path" => "not_found#show", via: :all, format: false
  end
end
