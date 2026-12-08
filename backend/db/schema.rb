# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_08_000002) do
  create_table "books", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "isbn", limit: 13
    t.string "title", null: false
    t.string "sub_title"
    t.string "series_name"
    t.string "authors"
    t.string "title_kana"
    t.string "author_kana"
    t.string "publisher"
    t.string "sales_date_raw"
    t.date "sales_date"
    t.integer "size"
    t.string "genre_id"
    t.text "cover_url"
    t.text "item_url"
    t.string "source", null: false
    t.bigint "owner_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["isbn"], name: "index_books_on_isbn", unique: true
    t.index ["owner_user_id"], name: "index_books_on_owner_user_id"
  end

  create_table "release_candidates", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "series_id", null: false
    t.bigint "book_id", null: false
    t.integer "volume"
    t.datetime "found_at", null: false
    t.string "category", null: false
    t.string "state", default: "new", null: false
    t.string "dismiss_reason"
    t.datetime "dismissed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_release_candidates_on_book_id"
    t.index ["series_id"], name: "index_release_candidates_on_series_id"
    t.index ["user_id", "book_id"], name: "index_release_candidates_on_user_id_and_book_id", unique: true
    t.index ["user_id"], name: "index_release_candidates_on_user_id"
  end

  create_table "series", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "name_kana"
    t.string "search_keyword"
    t.string "author_key"
    t.string "preferred_format", default: "any", null: false
    t.boolean "tracking", default: true, null: false
    t.datetime "last_checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_series_on_user_id"
  end

  create_table "sessions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "settings", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.boolean "show_missing_backlist", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_settings_on_user_id", unique: true
  end

  create_table "tags", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false, collation: "utf8mb4_0900_as_ci"
    t.string "kind", null: false
    t.integer "sort_order", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "kind", "name"], name: "index_tags_on_user_id_and_kind_and_name", unique: true
    t.index ["user_id"], name: "index_tags_on_user_id"
  end

  create_table "user_book_tags", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_book_id", null: false
    t.bigint "tag_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["tag_id"], name: "index_user_book_tags_on_tag_id"
    t.index ["user_book_id", "tag_id"], name: "index_user_book_tags_on_user_book_id_and_tag_id", unique: true
  end

  create_table "user_books", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "book_id", null: false
    t.bigint "series_id"
    t.integer "volume"
    t.string "read_status"
    t.string "purchase_status", null: false
    t.string "media_type"
    t.bigint "store_tag_id"
    t.integer "rating"
    t.text "memo"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_user_books_on_book_id"
    t.index ["series_id"], name: "index_user_books_on_series_id"
    t.index ["store_tag_id"], name: "index_user_books_on_store_tag_id"
    t.index ["user_id", "book_id"], name: "index_user_books_on_user_id_and_book_id", unique: true
    t.index ["user_id"], name: "index_user_books_on_user_id"
  end

  create_table "users", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "login_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "password_digest", null: false
    t.index ["login_id"], name: "index_users_on_login_id", unique: true
  end

  add_foreign_key "books", "users", column: "owner_user_id"
  add_foreign_key "release_candidates", "books"
  add_foreign_key "release_candidates", "series", on_delete: :cascade
  add_foreign_key "release_candidates", "users"
  add_foreign_key "series", "users"
  add_foreign_key "sessions", "users", on_delete: :cascade
  add_foreign_key "settings", "users"
  add_foreign_key "tags", "users"
  add_foreign_key "user_book_tags", "tags", on_delete: :cascade
  add_foreign_key "user_book_tags", "user_books", on_delete: :cascade
  add_foreign_key "user_books", "books"
  add_foreign_key "user_books", "series", on_delete: :nullify
  add_foreign_key "user_books", "tags", column: "store_tag_id", on_delete: :nullify
  add_foreign_key "user_books", "users"
end
