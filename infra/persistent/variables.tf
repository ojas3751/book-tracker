variable "region" {
  description = "AWS のリージョン"
  type        = string
  default     = "ap-northeast-1" # 東京。infra と同じにする
}

variable "name_prefix" {
  description = "作るものの名前の先頭。作業者ユーザーの権限は、この名前で始まるものに限っている"
  type        = string
  default     = "booktracker"
}

variable "log_retention_days" {
  description = "エラーの記録を残す日数（要件定義書 7.6）"
  type        = number
  default     = 7
}
