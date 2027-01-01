require "rails_helper"

RSpec.describe Isbn do
  it "書き方のばらつきを除いて13桁にする" do
    [ "9784088725093", "978-4-08-872509-3", " 4-08-872509-3 ", "４０８８７２５０９３" ].each do |value|
      expect(described_class.parse(value)).to eq("9784088725093"), value
    end
    expect(described_class.parse("0-8044-2957-x")).to eq "9780804429573"
  end

  it "ISBN の形でなければ nil" do
    [ "408872509", "12345678901234", "abc", "", nil ].each do |value|
      expect(described_class.parse(value)).to be_nil, value.inspect
    end
  end
end
