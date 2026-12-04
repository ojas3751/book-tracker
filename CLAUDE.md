# このリポジトリでの作業ルール

作業の進め方（Issue → ブランチ → PR、ブランチ名、コミットの形式、禁止事項）は、全プロジェクト共通のルール（`~/.claude/CLAUDE.md`）に従う。ここには、このリポジトリ固有のことだけを書く。

---

## ラベル

Issue と PR には **種類を1つ**、**領域を1つ以上**付ける。

| 種類 | `feat` `fix` `docs` `chore` `refactor` |
| --- | --- |
| **領域** | `requirements` `mock` `frontend` `backend` `db` `infra` |

| 領域 | 用途 |
| --- | --- |
| `requirements` | 要件定義・仕様 |
| `mock` | UI確認用のモック |
| `frontend` | 画面（Next.js） |
| `backend` | サーバー側（Ruby on Rails） |
| `db` | データベース（MySQL）、テーブルの定義と変更（マイグレーション） |
| `infra` | 開発環境（Docker）・CI・AWS（Terraform）・リポジトリの設定（README、CLAUDE.md など） |

技術構成は [要件定義書](docs/requirements.md) の7章。

---

## ディレクトリ

| パス | 中身 |
| --- | --- |
| `docs/` | 要件定義書などのドキュメント |
| `mock/` | UI確認用のモック（HTML＋JavaScript、ダミーデータ） |
| `backend/` | サーバー側（Ruby on Rails、API だけのモード） |
| `compose.yaml` | 手元の開発用の Docker の設定（Rails と MySQL） |

---

## 手元での起動

- `docker compose up` で Rails と MySQL が起動する。Rails のコマンドは `docker compose exec api bin/rails ...` のようにコンテナの中で動かす
- Ruby・Rails は Windows に直接入れない

| もの | ポート |
| --- | --- |
| Rails | 3000 |
| MySQL | 3306 |

どちらも `127.0.0.1` にだけ開けている。

---

## 参照

- [README](README.md) — プロジェクトの概要と現在の状況
- [要件定義書](docs/requirements.md) — 仕様の正本。決まったことは必ずここに反映する
- [実装計画](docs/implementation-plan.md) — 本実装までの段階と順番。進み具合や決まったことが変わったら直す
