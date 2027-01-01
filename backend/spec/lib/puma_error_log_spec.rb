require "rails_helper"
require "puma/server"
require Rails.root.join("config/puma_error_log").to_s

# Puma が断るリクエストの記録に、値を残さない（要件定義書 7.6、Issue #142）。本物の Puma を立てて送る
RSpec.describe PumaErrorLogWithoutRequest do
  secret = "SECRETVALUE"
  common = "Host: localhost\r\nX-Forwarded-For: 192.0.2.9\r\nCookie: session_id=#{secret}\r\nConnection: close\r\n"

  # PUMA_DEBUG を付けると、Puma はヘッダーと本文も書こうとするので、付けた場合を確かめる
  def log_of(raw)
    log_writer = Puma::LogWriter.strings(env: { "PUMA_DEBUG" => "1" })
    server = Puma::Server.new(->(_env) { [ 200, {}, [] ] }, nil, log_writer: log_writer, min_threads: 1, max_threads: 1)
    server.add_tcp_listener("127.0.0.1", 0)
    server.run
    TCPSocket.open("127.0.0.1", server.connected_ports.first) do |socket|
      socket.write(raw)
      socket.read
    end
    server.stop(true)
    log_writer.stderr.string
  end

  {
    "対応していないメソッド" => "PROPFIND /x?q=#{secret} HTTP/1.1\r\n#{common}\r\n",
    "長すぎるヘッダーの名前" => "GET /x?q=#{secret} HTTP/1.1\r\n#{common}X-#{'A' * 300}: 1\r\n\r\n",
    "ヘッダーの値に制御文字" => "GET /x?q=#{secret} HTTP/1.1\r\n#{common}X-Probe: a\x01b\r\n\r\n",
    "長すぎるクエリ" => "GET /x?q=#{secret}#{'a' * 11_000} HTTP/1.1\r\n#{common}\r\n",
    "Content-Length の値が誤り" => "POST /x?q=#{secret} HTTP/1.1\r\n#{common}Content-Length: #{secret}\r\n\r\n"
  }.each do |name, raw|
    it "#{name}でも、クエリ、IP アドレス、ヘッダーを書かない" do
      log = log_of(raw)

      expect(log).to include("HTTP parse error", "Puma::HttpParserError")
      expect(log).not_to include(secret, "192.0.2.9", "127.0.0.1", "COOKIE", "session_id", "/x")
    end
  end

  it "暗号化の接続の誤りの見出しは、相手の IP アドレスを除く" do
    line = Puma::ErrorLogger.new(StringIO.new).title(text: "SSL error, peer: 192.0.2.9, peer cert: ")

    expect(line).to end_with("SSL error")
  end
end
