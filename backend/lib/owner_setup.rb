# 固定のユーザー（このアプリを使う1人）を、環境変数の ID とパスワードから作る（要件定義書 7.5）。
# 呼び出し：bin/rails owner:setup（lib/tasks/owner.rake）
#
# - 初期値はコードに書かない。環境変数が空なら、ユーザーを作らずに止める
# - パスワードを変える画面は無いので、環境変数のパスワードを正とする。変わっていれば書き換え、ログイン中の状態をすべて切る
# - 別の ID のユーザーが既にいれば止める（登録データがそのユーザーに付いているため、黙って増やさない）
class OwnerSetup
  class Error < StandardError; end

  LOGIN_ID_ENV = "OWNER_LOGIN_ID".freeze
  PASSWORD_ENV = "OWNER_PASSWORD".freeze

  # 結果を :created（作った）、:updated（パスワードを書き換えた）、:unchanged（何もしなかった）で返す
  def self.run!(env = ENV)
    new(login_id: env[LOGIN_ID_ENV], password: env[PASSWORD_ENV]).run!
  end

  def initialize(login_id:, password:)
    @login_id = login_id
    @password = password
  end

  def run!
    raise Error, "環境変数 #{LOGIN_ID_ENV} が空です。ユーザーは作りませんでした" if @login_id.blank?
    raise Error, "環境変数 #{PASSWORD_ENV} が空です。ユーザーは作りませんでした" if @password.blank?
    if User.where.not(login_id: @login_id).exists?
      raise Error, "#{LOGIN_ID_ENV} と違う ID のユーザーが既にいます。ID を変えるときは、DB の users を直接直してください"
    end

    user = User.find_by(login_id: @login_id)
    return create_user if user.nil?
    return :unchanged if user.authenticate(@password)

    User.transaction do
      save!(user)
      user.sessions.delete_all
    end
    :updated
  end

  private

  def create_user
    save!(User.new(login_id: @login_id))
    :created
  end

  def save!(user)
    user.password = @password
    return if user.save

    # 入力チェックのメッセージには、パスワードそのものは入らない
    raise Error, "ユーザーを保存できませんでした：#{user.errors.full_messages.join('、')}"
  end
end
