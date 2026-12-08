namespace :owner do
  desc "固定のユーザーを、環境変数 OWNER_LOGIN_ID と OWNER_PASSWORD から作る（パスワードが変わっていれば書き換える）"
  task setup: :environment do
    result = OwnerSetup.run!
    puts({ created: "ユーザーを作りました", updated: "パスワードを書き換え、ログイン中の状態を切りました", unchanged: "変更はありません" }.fetch(result))
  rescue OwnerSetup::Error => e
    abort e.message
  end
end
