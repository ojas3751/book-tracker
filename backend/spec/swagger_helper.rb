# frozen_string_literal: true

require "rails_helper"

# API の定義（OpenAPI）を、spec/requests のテストから作る（要件定義書 7.3）。
# 作り方：bin/rails rswag:specs:swaggerize
# できたファイル（openapi/openapi.yaml）から、画面側で TypeScript の型を作る（frontend の npm run gen:api）。
RSpec.configure do |config|
  config.openapi_root = Rails.root.join("openapi").to_s

  config.openapi_specs = {
    "openapi.yaml" => {
      openapi: "3.0.1",
      info: {
        title: "book-tracker API",
        version: "v1"
      },
      paths: {},
      components: {
        schemas: {
          # ログイン中のユーザー（app/controllers/api/sessions_controller.rb）
          CurrentUser: {
            type: :object,
            properties: {
              user: {
                type: :object,
                properties: {
                  login_id: { type: :string, description: "ログインの ID" }
                },
                required: %w[login_id]
              }
            },
            required: %w[user]
          },
          # どの API でも、エラーはこの形で返す（app/controllers/concerns/error_handling.rb）
          Error: {
            type: :object,
            properties: {
              error: {
                type: :object,
                properties: {
                  code: { type: :string, description: "エラーコード（種類の記号-番号。app/errors/error_codes.rb）", example: "RQ-02" },
                  receipt: { type: :string, description: "1回ごとの受付番号（16進数8桁）。画面では先頭に # を付けて出す", pattern: "^[0-9a-f]{8}$", example: "3f9a1c2b" },
                  message: { type: :string, description: "短い説明。処理の詳しい中身は入れない", example: "見つかりませんでした" }
                },
                required: %w[code receipt message]
              }
            },
            required: %w[error]
          }
        }
      }
    }
  }

  config.openapi_format = :yaml
end
