require "swagger_helper"

# タグと購入場所の一覧（要件定義書 3.3）
RSpec.describe "Tag API", type: :request do
  let(:user) { create_user }

  path "/api/tags" do
    get "タグと購入場所の一覧を返す" do
      tags "registration"
      produces "application/json"
      description "kind が store は購入場所、general は自由なタグ。種類ごとに並び順で返す"

      response "200", "一覧" do
        schema "$ref" => "#/components/schemas/TagList"
        before do
          user.tags.create!(name: "お気に入り", kind: :general)
          create_user.tags.create!(name: "他人の", kind: :general)
          sign_in(user)
        end

        run_test! do |response|
          tags = response.parsed_body["tags"]
          expect(tags.map { |tag| [ tag["kind"], tag["name"] ] }).to eq [
            [ "general", "お気に入り" ],
            *User::INITIAL_STORE_TAG_NAMES.map { |name| [ "store", name ] }
          ]
        end
      end

      response "401", "ログインしていない（AU-01）" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "AU-01"
        end
      end
    end
  end
end
