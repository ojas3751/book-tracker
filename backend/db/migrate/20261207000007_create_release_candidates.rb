# 新刊候補（要件定義書 3.7、5章）。新刊候補は API から取るので、本（books）は必ず ISBN を持つ
class CreateReleaseCandidates < ActiveRecord::Migration[8.1]
  def change
    create_table :release_candidates do |t|
      t.references :user, null: false, foreign_key: true
      # シリーズを消したら、そのシリーズの候補も消す（3.9）
      t.references :series, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: true
      # 候補を見つけたときにタイトルから取った巻数（3.7.5）。取れなければ null
      t.integer :volume
      # 見つけた新刊検索の時刻。シリーズの last_checked_at と同じなら NEW の目印を付ける（3.7.8）
      t.datetime :found_at, null: false
      t.string :category, null: false
      t.string :state, null: false, default: "new"
      t.string :dismiss_reason
      t.datetime :dismissed_at

      t.timestamps

      # 同じ本を二重に記録しない（3.7.3。状態は問わない）。
      # 索引はテーブルの中で作る（戻すときに、外部キーが使っている索引を先に消さないため）
      t.index [ :user_id, :book_id ], unique: true
    end
  end
end
