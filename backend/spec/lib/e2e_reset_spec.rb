require "rails_helper"

# DB を丸ごと消す処理なので、消してはいけない DB で止まることを確かめる。
# 実際の作り直しは、E2E テストを動かすたびに通る
RSpec.describe E2eReset do
  def config(database) = instance_double(ActiveRecord::DatabaseConfigurations::HashConfig, database:)

  before do
    allow(ActiveRecord::Tasks::DatabaseTasks).to receive(:purge)
    allow(ActiveRecord::Tasks::DatabaseTasks).to receive(:load_schema)
    allow(OwnerSetup).to receive(:run!)
  end

  def expect_nothing_done
    expect(ActiveRecord::Tasks::DatabaseTasks).not_to have_received(:purge)
    expect(ActiveRecord::Tasks::DatabaseTasks).not_to have_received(:load_schema)
    expect(OwnerSetup).not_to have_received(:run!)
  end

  it "開発の環境で、名前が _e2e で終わる DB は、作り直してユーザーを作る" do
    target = config("book_tracker_e2e")

    described_class.run!(env_name: "development", config: target)

    expect(ActiveRecord::Tasks::DatabaseTasks).to have_received(:purge).with(target).ordered
    expect(ActiveRecord::Tasks::DatabaseTasks).to have_received(:load_schema).with(target).ordered
    expect(OwnerSetup).to have_received(:run!).ordered
  end

  it "開発用の DB など、名前が _e2e で終わらない DB は消さない" do
    %w[book_tracker_development book_tracker book_tracker_e2e_old].push(nil).each do |database|
      expect { described_class.run!(env_name: "development", config: config(database)) }
        .to raise_error(E2eReset::Error, /_e2e/)
    end
    expect_nothing_done
  end

  it "開発ではない環境では、DB 名が _e2e でも消さない" do
    %w[production test].each do |env_name|
      expect { described_class.run!(env_name:, config: config("book_tracker_e2e")) }
        .to raise_error(E2eReset::Error, /開発の環境/)
    end
    expect_nothing_done
  end
end
