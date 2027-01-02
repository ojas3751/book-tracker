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
| `local-docs/` | 手元にだけ置く資料（どの外部 API を使うかの判断に使った調べものなど）。Git で管理しないので、ほかの文書からリンクしない |
| `mock/` | UI確認用のモック（HTML＋JavaScript、ダミーデータ） |
| `backend/` | サーバー側（Ruby on Rails、API だけのモード） |
| `backend/openapi/openapi.yaml` | API の定義。`backend/spec/requests` のテストから作る |
| `frontend/` | 画面（Next.js）。静的なファイルとして書き出す |
| `frontend/src/lib/api/` | API を呼ぶクライアントと、API の定義から作った型（`schema.d.ts`） |
| `compose.yaml` | 手元の開発用の Docker の設定（Rails と MySQL） |
| `infra/` | AWS の設計図（Terraform）。作業のたびに作って消すもの。使い方は `infra/README.md` |
| `infra/persistent/` | AWS の設計図のうち、消さないもの（S3 バケット、エラーの記録の置き場、Rails の秘密の鍵） |
| `scripts/aws/` | AWS に載せるスクリプト（作業の始め `start.ps1`、途中の入れ替え `deploy.ps1`、作業の終わり `stop.ps1`）と、書き込みのできる一時的な鍵を今の画面に入れる `login.ps1`。apply・destroy と S3 への書き込みを含むので、ユーザーが打つ。使い方は `infra/README.md` |
| `.amazon-linux-version` | EC2 と、Rails の部品を組み立てる Docker が使う Amazon Linux の版。ここにだけ書く |
| `.claude/hooks/guard-aws.ps1` | Claude に AWS の実物を変える操作と、秘密情報の入ったファイル（`~/.aws`、state と tfvars、手元の `.env` や鍵のファイル）を読む操作をさせないフック（`.claude/settings.json` で使う） |

---

## 手元での起動

- `docker compose up` で Rails と MySQL が起動する。Rails のコマンドは `docker compose exec api bin/rails ...` のようにコンテナの中で動かす
- Ruby・Rails は Windows に直接入れない
- 画面は Windows の Node.js で動かす（`frontend/` で `npm run dev`）
- ログインするユーザーは、リポジトリ直下の `.env` に `OWNER_LOGIN_ID` と `OWNER_PASSWORD`（12文字以上）を書き（見本は `.env.example`）、`docker compose up -d` のあと `docker compose exec api bin/rails owner:setup` で作る。初期値はコードに書かない

| もの | ポート |
| --- | --- |
| Rails | 3000 |
| 画面（`npm run dev`） | 3001 |
| MySQL | 3306 |
| E2E 用の Rails（`api-e2e`） | 3100 |
| E2E 用の画面 | 3101 |

E2E 用の2つは `npm run e2e` が起動するもので、ふだんは動いていない（下の「検査とテスト」）。

Rails と MySQL は `127.0.0.1` にだけ開けている。画面は `http://127.0.0.1:3001` で開く（`localhost` だと Rails と別のサイトになり、ログインの Cookie が届かない）。画面の dev サーバーは、同じ LAN の端末から見た目を確かめられるよう、わざと LAN にも開けている（Next.js の既定のまま）。ただし API の宛先が `127.0.0.1:3000` なので、PC 以外から開くと API は呼べない（NW-01 になる）。また、開発サーバーは許したホスト名（`frontend/next.config.ts` の `allowedDevOrigins`）以外から開かれると画面が動かないので、LAN の端末から見るときは PC の LAN のアドレスを足す。

---

## 検査とテスト

CI（`.github/workflows/ci.yml`）と同じものを手元で動かすときのコマンド。

| 対象 | コマンド |
| --- | --- |
| Rails | `docker compose exec api bin/ci`（RuboCop、安全性の検査、RSpec） |
| 画面 | `frontend/` で `npm run lint`、`npm run typecheck`、`npm test`、`npm run build` |
| AWS の設計図 | `terraform -chdir=infra fmt -check`、`terraform -chdir=infra validate`（`infra/persistent` も同じ）。初めてのときは `terraform -chdir=infra init`。CI には入っていない |
| 画面を本物のブラウザで動かすテスト（E2E） | `frontend/` で `npm run e2e`（Playwright）。ふだんの開発とは別の Rails（compose.yaml の `api-e2e`）と画面を起動するので、手で試す画面を開いたまま流せる。初めてのときは `npx playwright install chromium` でブラウザを入れる |

E2E テストの DB は `book_tracker_e2e` で、流すたびに空から作り直す（`bin/rails e2e:reset`。開発の環境で、DB 名が `_e2e` で終わるときだけ動く）。本の情報は偽の取得先で、ログインはダミーの ID とパスワード（`frontend/e2e/env.ts`）。ID やパスワード、ポートを変えるときは、`env.ts`、compose.yaml の `api-e2e`、`.github/workflows/ci.yml` をそろえる。E2E 用の画面の出力先は `frontend/.next/e2e`、型の設定は `frontend/tsconfig.e2e.json`（本体の `tsconfig.json` を Next.js に書き換えられないため）

---

## AWS（Terraform）

AWS のアカウントは、ほかのアプリと共用している（要件定義書 7.1）。

- Claude が実行してよいのは `terraform fmt`・`validate`・`plan` と、AWS の読み取りだけ。プロファイルは読み取り専用の `booktracker-readonly` を使う（`$env:AWS_PROFILE='booktracker-readonly'`）
- `terraform apply`・`destroy` など AWS の実物を変える操作は、ユーザーが行う。必要なときは打つコマンドを伝えて止まる（`.claude/hooks/guard-aws.ps1` でも止める）
- フックは、一覧にある読み取りと `fmt`・`validate`・`plan` などだけを通し、ほかは止める。検索の語やコミット・PR の文章に `terraform` や `aws` が入っているだけなら止めないが、state などのファイル名や `--profile` は文章の中でも止まる。そのときは文章をファイルに書いて渡す（`git commit -F`、`gh pr edit --body-file`）
- `infra/` の中を検索するときは Grep ツールか `git grep` を使う（`.gitignore` に書いた state を読まない）。`infra/` やそれを含むフォルダをまとめて `Select-String` や `Get-Content` に渡すと（一覧を変数に入れてから渡す、`infra/` に移ってから `*` で渡す、も同じ）、state の中身が表示されうるので、フックが止める。`git grep --no-index` や `rg -uu` も `.gitignore` を無視するので止める。ただし、読む書き方は無数にあり、すべては止められない。フックが止めなくても、state や `~/.aws` に届く読み方はしない
- フックが起動できない・時間切れになったときも止まるように、`.claude/settings.json` に `onFailure: block` を付けている。Claude Code 2.1.295 以降で効く（古い版では、そのときだけ素通りする）
- `.tf` の `provider` にプロファイルを書かない。書くと plan が書き込みのできる鍵で動いてしまう
- `terraform.tfstate` と `terraform.tfvars` は秘密情報（自宅の IP など）を含みうるので読まない。DB のパスワードと Rails の秘密の鍵は state に残さない作り（`infra/README.md`）だが、読まない決まりは変えない
- `infra/` の plan は `infra/persistent/` を apply したあとでないと通らない。apply する前に確かめたいときは、`infra/` を作業用のフォルダに写し、仮の値の state を置いて plan する（リポジトリの `infra/persistent/` には置かない）

### 決まった書き方（秘密に近い場所）

フックは、珍しい書き方までは見分けきれない。そのため Claude は、`infra/` と AWS に関わるコマンドを、次の書き方だけで打つ（PowerShell ツールを使う）。

| やりたいこと | 書き方 |
| --- | --- |
| 準備する（初めてのとき） | `terraform -chdir=infra init` |
| `infra/` の中を検索する | Grep ツール（`glob: "*.tf"` を付ける）か、`git grep -n "<語>" -- infra` |
| `infra/` のファイルの一覧を見る | `git ls-files infra` |
| `infra/` のファイルを読む・直す | Read・Edit ツールで、Git で管理しているファイルを1つずつ |
| 書き方と誤りを調べる | `terraform -chdir=infra fmt -check`、`terraform -chdir=infra validate` |
| 作る予定を見る | `$env:AWS_PROFILE='booktracker-readonly'; terraform -chdir=infra plan -refresh=false` |
| 何が作られているかを見る | `$env:AWS_PROFILE='booktracker-readonly'; terraform -chdir=infra state list` |
| AWS の状態を見る | `$env:AWS_PROFILE='booktracker-readonly'; aws <サービス> describe-… --region ap-northeast-1 --query "<要る項目だけ>" --output text`（`list-…` も同じ形。`get-…` などほかの操作は使わず、要るときは聞く。IAM は下の行の操作だけ） |
| パラメータがあるか、暗号化されているかを確かめる | 上の形で `aws ssm describe-parameters --parameter-filters "Key=Name,Option=BeginsWith,Values=/booktracker/"`（このアプリのものに絞る。取り出すのは名前・タイプ・KMS のキーだけ。値は読まない） |
| 読み取り専用のロールの権限を見る | `$env:AWS_PROFILE='booktracker-readonly'; aws iam <操作> … --region ap-northeast-1 --query "<要る項目だけ>" --output text`（操作は `get-role`、`get-role-policy`、`get-policy`、`get-policy-version`、`simulate-principal-policy`、`list-role-policies`、`list-attached-role-policies`、`list-user-policies`、`list-attached-user-policies`、`list-policy-versions`、`list-instance-profiles-for-role`、`list-mfa-devices`、`list-access-keys`（状態だけを見る）。`aws sts get-caller-identity` も同じ形） |
| コミットや PR の文章に、止められる語が入る | 文章をファイルに書き、`git commit -F`、`gh pr create --body-file` で渡す |

`infra/persistent/` も、`-chdir=infra/persistent` にして同じ形で使う。

- AWS の結果を Issue・PR・コミット・文書に書くときは、アカウント ID（12桁の数字）を消すか、ダミーの `111122223333` に置き換える（このリポジトリは公開しているため）
- 読み取り専用のロールは、`booktracker` のパラメータの値と DB のバックアップを読めないようにしてある（`infra/README.md`）。そのため plan には `-refresh=false` を付ける。`infra` を動かしている間の plan は、ユーザーに頼む
- 表にある `AWS_PROFILE` のほかの環境変数（`TF_LOG` など）や、`-out` は足さない
- 上の「`infra/` を作業用のフォルダに写して plan する」手順は、始める前にユーザーに聞く。フォルダごと写すと、本物の state と tfvars も一緒に写るため
- `infra/`・リポジトリ全体・ホームのフォルダを対象にするときは、次の形を使わない：一覧を `|` で渡して中身を読む、パスやコマンドの名前を変数に入れる、繰り返し（`foreach`、`for`、`while`）の中で読む、`cmd /c` や `bash -c` など別のシェルを通す、`findstr`、.NET の機能（`[IO.File]` など）で読む
- 表の形で足りないとき、フックに止められたときは、別の書き方を工夫しない。やりたいことと理由をユーザーに伝えて聞く。よいとなった形は、この表に足す

---

## API を変えたとき

Next.js の静的な書き出しでは、サーバーで動く機能（rewrites、Server Actions、Route Handlers での動的な処理、既定の画像の最適化など）は使わない（要件定義書 7.3）。

API を足したり形を変えたりしたら、次の順で型を作り直し、定義と型の両方をコミットする。

1. `backend/spec/requests` のテスト（rswag）を書く・直す
2. `docker compose exec api bin/rails rswag:specs:swaggerize`（`RAILS_ENV=test` を付ける）で `openapi.yaml` を作り直す
3. `frontend/` で `npm run gen:api` を実行して型を作り直す

---

## 参照

- [README](README.md) — プロジェクトの概要と現在の状況
- [要件定義書](docs/requirements.md) — 仕様の正本。決まったことは必ずここに反映する
- [モック](mock/README.md) — 画面の見た目と細かい動きの正本。要件定義書と食い違ったら要件定義書に合わせ、モックは直さない。見せかけの部分（ログイン、ダミーのデータ、ページを開いている間だけの保存）は本実装に移さない
- [実装計画](docs/implementation-plan.md) — 本実装までの段階と順番。進み具合や決まったことが変わったら直す
