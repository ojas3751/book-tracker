require "rails_helper"

RSpec.describe Setting do
  it "1人のユーザーに設定は1つだけ" do
    user = create_user
    expect(Setting.new(user: user)).not_to be_valid
  end
end
