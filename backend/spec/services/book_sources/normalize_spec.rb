require "rails_helper"

RSpec.describe BookSources::Normalize do
  it "発売日のいろいろな書き方を、比較用の日付にする（3.7.6）" do
    {
      "2027-01-04" => Date.new(2027, 1, 4), "1997.12" => Date.new(1997, 12, 1), "1997.1" => Date.new(1997, 1, 1),
      "〔１９９７．１２〕" => Date.new(1997, 12, 1), "c1999" => Date.new(1999, 1, 1), "[9999]-" => Date.new(9999, 1, 1),
      "1999年9月" => Date.new(1999, 9, 1), "2026年12月上旬頃" => Date.new(2026, 12, 5),
      "2026年12月中旬" => Date.new(2026, 12, 15), "2026年12月下旬" => Date.new(2026, 12, 25),
      "1997.12 (第9刷)" => Date.new(1997, 12, 1), "1997-1999" => Date.new(1997, 1, 1),
      "2026-02-30" => Date.new(2026, 2, 1), "2026.13" => Date.new(2026, 1, 1), "不明" => nil, nil => nil
    }.each do |value, date|
      expect(described_class.sales_date(value)).to eq(date), "#{value.inspect} → #{date.inspect}"
    end
  end

  it "取得先が分けて返す巻数を数にする（2.2、3.7.5）" do
    {
      "巻116" => 116, "[2]" => 2, "[2] (海の章)" => 2, "5" => 5, "５" => 5, "Vol.9" => 9, "第3巻" => 3, "巻一" => 1, "巻十" => 10,
      "巻二十三" => 23, "巻百五" => 105, "巻百〇五" => 105, "巻2 (Versus!!バギー海賊団)" => 2, "巻4/4" => 4,
      # 十・百を使わずに数字を並べた形は、桁として読む
      "巻一二" => 12, "巻一〇" => 10, "巻一〇五" => 105,
      "13-14-15" => nil, "13-14" => nil, "巻40億" => nil, "巻四十億" => nil, "巻千" => nil, "COLOR WALK 9" => nil,
      "ローグタウン編" => nil, "下町編" => nil, nil => nil
    }.each do |value, volume|
      expect(described_class.volume(value)).to eq(volume), "#{value.inspect} → #{volume.inspect}"
    end
  end

  it "分冊は、何巻目かが分かるときだけ、その番号にする（3.7.5）" do
    {
      "4-1" => 4, "4-3" => 4, "4-I" => 4, "4 上" => 4, "4(下)" => 4, "4上" => 4, "4-下" => 4, "第4巻上" => 4,
      "上" => nil, "中" => nil, "下" => nil, "上巻" => nil, "下巻" => nil, "前編" => nil, "後編" => nil,
      "上下" => nil, "4下町" => nil
    }.each do |value, volume|
      expect(described_class.volume(value)).to eq(volume), "#{value.inspect} → #{volume.inspect}"
    end
  end

  it "巻の欄が単なる番号でないときは、その文字をタイトルの後ろに付ける" do
    {
      "上" => "架空の冒険 上", "下巻" => "架空の冒険 下巻", "４－１" => "架空の冒険 4-1", ": セット" => "架空の冒険 セット",
      "巻116" => "架空の冒険", "第3巻" => "架空の冒険", "巻二" => "架空の冒険", "巻2 (海の章)" => "架空の冒険", "[10] (海の章)" => "架空の冒険", nil => "架空の冒険"
    }.each do |value, title|
      expect(described_class.title_with_volume("架空の冒険", value)).to eq(title), value.inspect
    end
    expect(described_class.title_with_volume("架空の冒険 上", "上")).to eq "架空の冒険 上"
    # タイトルの言葉が同じ字で終わるだけのときは、付ける
    expect(described_class.title_with_volume("坂の上", "上")).to eq "坂の上 上"
  end

  it "レーベル名の通し番号を除く" do
    {
      "架空文庫 ; 7" => "架空文庫", "架空文庫 ; ロ-1-7. 架空の冒険 ; 7" => "架空文庫",
      "架空コミックス" => "架空コミックス", nil => nil
    }.each do |value, name|
      expect(described_class.series_name(value)).to eq(name), value.inspect
    end
  end

  it "著者名の書き方をそろえる（2.2）" do
    [ "尾田, 栄一郎, 1975-", "尾田/栄一郎", "尾田／栄一郎", "[尾田/栄一郎]", "尾田 栄一郎", "尾田, 栄一郎, 1975-2050" ].each do |value|
      expect(described_class.name(value)).to eq("尾田 栄一郎"), value
    end
    expect(described_class.names([ "尾田, 栄一郎", "尾田 栄一郎", "見本太郎" ])).to eq "尾田 栄一郎/見本太郎"
    expect(described_class.names([])).to be_nil
  end

  it "タイトルは、全角の英数字と空白だけを半角にする" do
    expect(described_class.title("Ｏｎｅ　Ｐｉｅｃｅ　１！？")).to eq "One Piece 1！？"
  end
end
