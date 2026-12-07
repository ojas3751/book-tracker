require "swagger_helper"

RSpec.describe "Health API", type: :request do
  path "/api/health" do
    get "Rails と DB につながっているかを返す" do
      tags "health"
      produces "application/json"

      response "200", "つながっている" do
        schema type: :object,
               properties: {
                 status: { type: :string, enum: %w[ok] },
                 database: { type: :string, enum: %w[ok] }
               },
               required: %w[status database]

        run_test! do |response|
          expect(response.parsed_body).to eq("status" => "ok", "database" => "ok")
        end
      end

      response "503", "DB につながらない" do
        schema type: :object,
               properties: {
                 status: { type: :string, enum: %w[error] },
                 database: { type: :string, enum: %w[unavailable] }
               },
               required: %w[status database]

        before do
          allow(ActiveRecord::Base.connection).to receive(:select_value)
            .and_raise(ActiveRecord::ConnectionNotEstablished)
        end

        run_test!
      end

      response "500", "サーバーの不具合" do
        schema "$ref" => "#/components/schemas/Error"

        before do
          allow(ActiveRecord::Base.connection).to receive(:select_value).and_raise(RuntimeError, "boom")
        end

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq "SV-01"
        end
      end
    end
  end
end
