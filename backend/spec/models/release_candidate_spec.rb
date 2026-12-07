require "rails_helper"

RSpec.describe ReleaseCandidate do
  let(:user) { create_user }
  let(:series) { create_series(user: user) }
  let(:book) { create_book }

  def build(**attrs)
    ReleaseCandidate.new({ user: user, series: series, book: book, found_at: Time.current, category: :new }.merge(attrs))
  end

  it "状態の既定は未判定（new）" do
    expect(build).to be_state_new
  end

  it "見つけた時刻がなければ保存できない" do
    expect(build(found_at: nil)).not_to be_valid
  end

  it "決まっていない分類は保存できない" do
    expect(build(category: "sequel")).not_to be_valid
  end

  it "同じ本を二重に記録できない（3.7.3）" do
    build.save!
    other_series = create_series(user: user, name: "別のシリーズ")
    expect(build(series: other_series)).not_to be_valid
  end

  it "ISBN のない本は候補にできない（5章）" do
    manual = create_book(source: :manual, isbn: nil, owner_user: user)
    expect(build(book: manual)).not_to be_valid
  end

  it "ほかのユーザーのシリーズの候補にはできない" do
    expect(build(series: create_series(user: create_user))).not_to be_valid
  end

  describe "対象外（3.7.7）" do
    it "対象外にした日があれば、理由はなくても保存できる" do
      expect(build(state: :dismissed, dismissed_at: Time.current)).to be_valid
      expect(build(state: :dismissed, dismissed_at: Time.current, dismiss_reason: :comicalize)).to be_valid
    end

    it "対象外にした日がなければ保存できない" do
      expect(build(state: :dismissed)).not_to be_valid
    end

    it "対象外でなければ、理由も日も入れられない（元に戻したら消す）" do
      expect(build(dismiss_reason: :other)).not_to be_valid
      expect(build(dismissed_at: Time.current)).not_to be_valid
    end
  end
end
