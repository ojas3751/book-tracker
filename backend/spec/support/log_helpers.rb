# Rails の記録に書かれた内容を、テストの中で受け取る補助
module LogHelpers
  def capture_rails_log
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io)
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
