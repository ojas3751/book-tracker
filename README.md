# book-tracker

シリーズ単位で新刊を追える読書管理Webアプリです。

既存の読書管理サービスの新刊通知は著者をフォローする形のものが多く、興味のない作品まで拾ってしまいます。このアプリでは追う単位をシリーズ（作品）にし、ボタンを押したときだけ、対象のシリーズの新刊を検索します。

## 主な機能（予定）

- **本の登録**：タイトル・著者・ISBNで外部APIを検索し、結果から選んで登録する
- **本棚**：登録した本をシリーズごとにまとめて表示する。グリッドとリストを切り替えられ、テキスト・タグ・状態で絞り込める
- **ステータス管理**：読書状態、購入状況（媒体・購入場所）、評価（星5つ、0.5刻み）、メモ、タグ
- **新刊検索**：シリーズ単位、または追跡中のシリーズを一括で検索し、新刊・未所持の既刊・別版に分けて候補を表示する。関係ない候補は「対象外」にできる

対象とする本はマンガ、ライトノベル、一般書（単行本・文庫・新書）です。

## 現在の状況

要件定義、UIを確認するためのモック、技術構成の決定、開発の準備（雛形と CI）、本実装の M1（土台）まで終えました。次は M2（本の登録）です。進み具合は[実装計画](docs/implementation-plan.md)に書いています。

| 項目 | 状態 |
|---|---|
| 要件定義 | 決定（見直し済み） |
| モック | 全画面を作成済み（[mock/](mock/README.md)） |
| 技術構成 | 決定（下の「技術構成」） |
| 実装 | 本実装の M1（土台）が終わった（テーブル、エラーの返し方、ログインの API、画面の色とエラーの表示、サイドメニューと重ねて開くページ、AWS の設計図と載せるスクリプト）。AWS に置いて動くことも確かめた（サーバーと DB は、使うときだけ作る）。本の機能はまだ無い |

## 技術構成

| 層 | 技術 |
|---|---|
| フロントエンド | Next.js（React＋TypeScript＋Tailwind CSS）。静的なファイルとして書き出す |
| バックエンド | Ruby on Rails（API だけのモード） |
| データベース | MySQL |
| インフラ | AWS（EC2＋RDS＋S3。Terraform で作業のたびに作って消す） |

選んだ理由と、比べたが採らなかった案は[要件定義書](docs/requirements.md)の7章に書いています。

## 手元での起動

必要なもの：Docker（Docker Desktop など）と Node.js 26。Ruby と MySQL を PC に直接入れる必要はありません。

### Rails と MySQL

```powershell
# 初回はイメージの取得と gem のインストールがあるため数分かかります
docker compose up -d

# 初回だけ：データベースを作る
docker compose exec api bin/rails db:prepare
```

初回だけ、ログインするユーザーを作ります。`.env.example` を `.env` という名前で写し（`.env` はコミットしません）、`OWNER_LOGIN_ID` と `OWNER_PASSWORD`（12文字以上）を書いてから、次を実行します。

```powershell
# .env を読み直すために、コンテナを作り直す
docker compose up -d

docker compose exec api bin/rails owner:setup
```

`http://127.0.0.1:3000/up` を開いて、緑の画面が出れば Rails が動いています。

```powershell
# 止める
docker compose down
```

### 画面（Next.js）

```powershell
cd frontend
npm install   # 初回だけ
npm run dev
```

`http://127.0.0.1:3001` を開いてログインし、本棚の画面が出れば、画面から Rails と DB まで通っています（ログインの確認で Rails と DB を使うため）。

`npm run dev` は `http://localhost:3001` と表示しますが、`localhost` では開かないでください。ブラウザは `localhost` と `127.0.0.1`（Rails）を別のサイトとして扱うため、ログインの Cookie が届かず、ログインしてもすぐログイン画面に戻ります。

静的なファイルとして書き出すときは `npm run build` です（`frontend/out/` にできます）。

DB の中身は Docker のボリュームに残るため、止めても消えません。

## ドキュメント

- [要件定義書](docs/requirements.md)
- [実装計画](docs/implementation-plan.md)：本実装までの進め方

## 利用するデータソース（予定）

- 楽天ブックス書籍検索API（メイン）
- Google Books API、openBD、NDLサーチ（補助）
