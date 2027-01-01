# 楽天の番号の列（size、genre_id）を、取得先によらない判型の列にする（要件定義書 2.1、5章）。
# この時点では本を登録する機能が無く books は空なので、値の移し替えはしない
class ReplaceRakutenColumnsWithBookFormat < ActiveRecord::Migration[8.1]
  def change
    remove_column :books, :size, :integer
    remove_column :books, :genre_id, :string
    # null は「判型が分からない」
    add_column :books, :book_format, :string, after: :sales_date
  end
end
