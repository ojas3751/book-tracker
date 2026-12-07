# 画面にエラーとして返したいときに raise する例外。種類は ErrorCodes のキーで渡す。
#   raise ApiError.new(:not_found)
# message はエラーの記録にだけ書き、画面には出さない。個人を特定できる情報や、登録した内容（メモなど）は入れない（6.2）
class ApiError < StandardError
  attr_reader :kind

  def initialize(kind, message = nil)
    ErrorCodes.fetch(kind) # 一覧にない種類なら、ここで KeyError にする
    @kind = kind
    super(message || kind.to_s)
  end
end
