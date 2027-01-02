namespace :e2e do
  desc "E2E テスト用の DB（名前が _e2e で終わるもの）を空から作り直し、ログインするユーザーを作る"
  task reset: :environment do
    E2eReset.run!
    puts "E2E テスト用の DB を作り直しました"
  rescue E2eReset::Error, OwnerSetup::Error => e
    abort e.message
  end
end
