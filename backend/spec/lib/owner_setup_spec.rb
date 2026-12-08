require "rails_helper"

# 固定のユーザーを環境変数から作る（lib/owner_setup.rb。要件定義書 7.5）
RSpec.describe OwnerSetup do
  let(:password) { "owner-password-1" }

  def run(login_id: "owner", password: self.password)
    described_class.run!("OWNER_LOGIN_ID" => login_id, "OWNER_PASSWORD" => password)
  end

  it "ユーザーがいなければ作る" do
    expect(run).to eq :created
    expect(User.authenticate_by(login_id: "owner", password: password)).to be_present
  end

  it "同じパスワードなら何もしない" do
    run
    expect(run).to eq :unchanged
  end

  it "パスワードが変わっていれば書き換え、ログイン中の状態をすべて切る" do
    run
    User.find_by!(login_id: "owner").sessions.create!

    expect(run(password: "new-password-12")).to eq :updated
    user = User.find_by!(login_id: "owner")
    expect(user.authenticate("new-password-12")).to be_truthy
    expect(user.sessions).to be_empty
  end

  it "環境変数が無ければ、ユーザーを作らずに止める" do
    expect { run(login_id: nil) }.to raise_error(OwnerSetup::Error, /OWNER_LOGIN_ID/)
    expect { run(password: "") }.to raise_error(OwnerSetup::Error, /OWNER_PASSWORD/)
    expect(User.count).to eq 0
  end

  it "パスワードが12文字より短ければ止め、メッセージにパスワードを入れない" do
    expect { run(password: "short-pw") }.to raise_error(OwnerSetup::Error) { |e| expect(e.message).not_to include("short-pw") }
    expect(User.count).to eq 0
  end

  it "別の ID のユーザーが既にいれば止める" do
    run
    expect { run(login_id: "someone-else") }.to raise_error(OwnerSetup::Error)
    expect(User.count).to eq 1
  end
end
