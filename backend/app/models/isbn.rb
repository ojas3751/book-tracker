# ISBN は 13 桁にそろえて持つ（要件定義書 2.1、5章）。
# そろえないと、同じ本を 10 桁と 13 桁で二重に登録できてしまう
module Isbn
  ISBN10 = /\A\d{9}[\dX]\z/

  # 書き方のばらつき（ハイフン、空白、全角）を除いて 13 桁にする。ISBN の形でなければ nil
  def self.parse(value)
    isbn = to13(value.to_s.unicode_normalize(:nfkc).gsub(/[\s\-‐−]/, "").upcase)
    isbn if isbn.match?(/\A\d{13}\z/)
  end

  # 10 桁の ISBN は 13 桁にする。それ以外はそのまま返す（形の確かめは呼ぶ側でする）。
  # 10 桁のチェックの数字は確かめない（13 桁では計算し直すので使わない）
  def self.to13(value)
    return value unless value.is_a?(String) && value.match?(ISBN10)

    body = "978#{value[0, 9]}"
    sum = body.each_char.with_index.sum { |digit, i| digit.to_i * (i.even? ? 1 : 3) }
    "#{body}#{(10 - sum % 10) % 10}"
  end
end
