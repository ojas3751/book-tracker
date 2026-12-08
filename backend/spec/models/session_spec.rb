require "rails_helper"

RSpec.describe Session do
  let(:session) { create_user.sessions.create! }

  it "最後に使ってから30日で切れる" do
    expect(session.expired?(session.updated_at + 30.days)).to be false
    expect(session.expired?(session.updated_at + 30.days + 1.second)).to be true
  end

  it "延ばすための書き込みは、前回から1時間たってから" do
    expect(session.needs_refresh?(session.updated_at + 59.minutes)).to be false
    expect(session.needs_refresh?(session.updated_at + 61.minutes)).to be true
  end

  it "ユーザーを消すと一緒に消える" do
    session.user.destroy!
    expect(Session.exists?(session.id)).to be false
  end
end
