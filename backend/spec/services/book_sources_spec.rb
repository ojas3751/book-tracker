require "rails_helper"

RSpec.describe BookSources do
  describe "取得先の切り替え（2.1）" do
    it "テストでは偽の取得先を使う" do
      expect(described_class.current).to be_a(BookSources::Fake)
    end

    it "設定で切り替える" do
      allow(Rails.configuration.x).to receive(:book_source).and_return("ndl")
      expect(described_class.current).to be_a(BookSources::Ndl)
    end

    it "知らない名前は失敗にする" do
      allow(Rails.configuration.x).to receive(:book_source).and_return("amazon")
      expect { described_class.current }.to raise_error(KeyError)
    end
  end

  describe BookSources::Fake do
    subject(:adapter) { described_class.new }

    it "タイトル、著者、ISBN（10桁・ハイフン付きでも）で探せる" do
      expect(adapter.search(title: "海辺").records.map(&:title)).to eq [ "海辺の時計店" ]
      expect(adapter.search(author: "見本太郎").records.size).to eq 2
      expect(adapter.search(isbn: "978-9999000073").records.map(&:title)).to eq [ "海辺の時計店" ]
      expect(adapter.search(title: "どこにも無い本").records).to be_empty
    end

    it "返す本は、そのまま登録できる形" do
      adapter.search(title: "の").records.select(&:isbn).uniq(&:isbn).each do |record|
        expect(Book.new(record.to_h.except(:volume))).to be_valid, record.title
      end
    end

    it "決まった語では失敗する" do
      expect { adapter.search(title: BookSources::Fake::FAILURE_KEYWORD) }.to raise_error(BookSources::RequestFailed)
      expect { adapter.search(title: BookSources::Fake::BUSY_KEYWORD) }.to raise_error(BookSources::RateLimited)
    end
  end
end
