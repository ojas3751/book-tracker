# E2E テスト用の DB を空から作り直し、ログインするユーザーを入れる（要件定義書 7.7）。
# 呼び出し：bin/rails e2e:reset（lib/tasks/e2e.rake）
#
# DB を丸ごと消すので、開発の環境で、DB 名が _e2e で終わるときだけ動く。
# 手元の開発用の DB（手で試した本棚）や本番の DB を消さないため
class E2eReset
  class Error < StandardError; end

  SUFFIX = "_e2e".freeze

  def self.run!(env_name: Rails.env, config: ActiveRecord::Base.connection_db_config)
    raise Error, "開発の環境でだけ動きます（今は #{env_name}）" unless env_name.to_s == "development"

    unless config.database.to_s.end_with?(SUFFIX)
      raise Error, "DB 名が #{SUFFIX} で終わらないので、消しません（今は #{config.database}）"
    end

    # db:reset は開発の環境だとテスト用の DB にも及ぶので、この DB だけを指定して作り直す
    ActiveRecord::Tasks::DatabaseTasks.purge(config)
    ActiveRecord::Tasks::DatabaseTasks.load_schema(config)
    OwnerSetup.run!
  end
end
