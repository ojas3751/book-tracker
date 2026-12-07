require "rails_helper"

RSpec.describe Series do
  let(:user) { create_user }

  it "追う判型の既定は any、追跡の既定はオン（3.5）" do
    series = create_series(user: user)
    expect(series).to be_preferred_format_any
    expect(series.tracking).to be true
  end

  it "表示名がなければ保存できない" do
    expect(Series.new(user: user, name: "")).not_to be_valid
  end

  it "決まっていない判型は保存できない" do
    expect(Series.new(user: user, name: "シリーズ", preferred_format: "hardcover")).not_to be_valid
  end

  describe "シリーズだけを消したとき（3.9）" do
    it "本は「シリーズなし」に戻り、そのシリーズの新刊候補は消える" do
      series = create_series(user: user)
      user_book = create_user_book(user: user, series: series)
      ReleaseCandidate.create!(user: user, series: series, book: create_book, found_at: Time.current,
                               category: :new, state: :dismissed, dismissed_at: Time.current)

      series.destroy!

      expect(user_book.reload.series).to be_nil
      expect(ReleaseCandidate.count).to eq 0
    end
  end
end
