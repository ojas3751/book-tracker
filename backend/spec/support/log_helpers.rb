# Rails の記録に書かれた内容を、テストの中で受け取る補助
module LogHelpers
  # level: :info にすると、本番と同じ細かさ（config/environments/production.rb の既定）で受け取る。
  # テストの既定（debug）では SQL の文も書かれるため
  def capture_rails_log(level: :debug)
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io, level: level)
    Rails.logger.broadcast_to(logger)
    yield
    io.string
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end
end

RSpec.configure do |config|
  config.include LogHelpers
end
