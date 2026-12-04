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
      paths: {}
    }
  }

  config.openapi_format = :yaml
end
