# infra（Terraform）

このアプリを AWS の上で動かすための、**サーバーやネットワークの設計図**。Terraform という道具が、この設計図のとおりに AWS の上へ作ったり、消したりする。

> **AWS に置いて動くことは確かめた（2026-12-30、M1-11）。** 確かめたことと、まだのことは、下の「作業の始めと終わり」にまとめた。サーバーと DB は作業のたびに作って消す。載せるスクリプトは [scripts/aws/](../scripts/aws/) にあり、使い方は下の「作業の始めと終わり」。構成を決めた理由は [要件定義書](../docs/requirements.md) の 7.4。

AWS のアカウントと、費用の安全装置（予算の通知、夜間の停止など）は、ほかのアプリと共用している（要件定義書 7.1、7.4）。

このフォルダには、Terraform が2つある。

| フォルダ | 作るもの | いつ消すか |
| --- | --- | --- |
| `infra/`（ここ） | ネットワーク・EC2・RDS など | **作業のたびに作って消す** |
| [infra/persistent/](persistent/) | S3 バケット（DB の退避・アプリの置き場・表紙の画像）、エラーの記録の置き場（CloudWatch Logs）、Rails の秘密の鍵 | **消さない**（記録＝state も別なので、`infra` の destroy では消えない） |

`infra` は `infra/persistent` の記録から名前を読むので、**先に `infra/persistent` を apply しておく**必要がある。

---

## 作るもの

### infra/persistent（消さない）

| ファイル | 中身 | 料金 |
| --- | --- | --- |
| [main.tf](persistent/main.tf) | S3 バケット。公開しない・暗号化・バージョニング。`backups/` と `artifacts/` は最新と1つ前の2世代だけ残す。`covers/` は消さない | 置いた量だけ（わずか） |
| [logs.tf](persistent/logs.tf) | Rails のエラーの記録の置き場（`/booktracker/rails`）。7日で自動的に消える | 送った量だけ（わずか） |
| [secrets.tf](persistent/secrets.tf) | Rails の秘密の鍵（Cookie の署名に使う）を作り、パラメータストアに置く | 無料 |

### infra（作って消す）

| ファイル | 中身 | 料金 |
| --- | --- | --- |
| [versions.tf](versions.tf) | Terraform と AWS プロバイダ（AWS を操作する部品）の版 | — |
| [variables.tf](variables.tf) | 外から渡す値の一覧（自分の IP、サーバーの種類、MySQL の版など） | — |
| [network.tf](network.tf) | VPC・パブリックサブネット・インターネットゲートウェイ・経路の表、RDS 用のプライベートサブネット 2つ | 無料 |
| [security.tf](security.tf) | セキュリティグループ（EC2 は自分の IP からの HTTP だけ、RDS は EC2 からの 3306 だけ） | 無料 |
| [iam.tf](iam.tf) | EC2 に持たせる権限（Session Manager で入る、パラメータストアの `/booktracker/` の下を読む。それ以外のパラメータを読むことは明示して禁止） | 無料 |
| [persistent.tf](persistent.tf) | `infra/persistent` の名前を読む。S3 への近道、EC2 に S3 と CloudWatch Logs を使う権限 | 無料 |
| [ec2.tf](ec2.tf) | EC2 `t3.micro`・ディスク 8GB。OS は [.amazon-linux-version](../.amazon-linux-version) に書いた版の Amazon Linux 2023 | **動かしている間だけかかる** |
| [rds.tf](rds.tf) | RDS `db.t3.micro`（MySQL 9.7.4・gp3 20GB）、DB のパスワードとその置き場（パラメータストア） | **動かしている間だけかかる** |
| [ec2-setup/](ec2-setup/) | EC2 を作った直後の手順（ユーザーデータ）：Ruby・nginx・CloudWatch エージェント・aws コマンドを入れる、スワップ 1GB、nginx の設定、Rails を動かす systemd の設定、エラーの記録の送り方 | — |
| [alarm.tf](alarm.tf) | 1時間ほぼ何もしていなければ EC2 を終了するアラーム | 無料枠の範囲 |
| [outputs.tf](outputs.tf) | 作った後に表示する値（URL、サーバーに入るコマンド、載せるスクリプトが使う名前） | — |

動かしている間の料金は、約 $0.05/時の見込み（未確認。請求の金額は、まだ確かめていない）。

読む順番のおすすめ：`network.tf` → `security.tf` → `iam.tf` → `ec2.tf` → `rds.tf` → `persistent.tf` → `alarm.tf`。外側（ネットワーク）から内側（サーバーとデータベース）へ向かう順になっている。

### 画面と API の通り道（nginx）

```
ブラウザ ──HTTP（自宅の IP からだけ）──> nginx（EC2 の 80番）
                                          ├─ /api/...     → Rails（同じ EC2 の 127.0.0.1:3000）
                                          ├─ /_next/static/... → 画面のファイル（ブラウザに長く覚えさせる）
                                          └─ それ以外     → 画面のファイル（/login → login.html、無ければ 404.html）
```

細かい理由は [ec2-setup/nginx.conf](ec2-setup/nginx.conf) のコメントと、要件定義書 7.4 の「設計図の細かい作り」。

---

## 名前と秘密情報の置き場

AWS に作るものの名前は `booktracker-` で始める（パラメータストアは `/booktracker/`）。作業者ユーザーが作ってよいロールは、名前の先頭がこれのものに限っている（下の「最初に1回だけやること」の 3）。

| パラメータストアの名前 | 中身 | 誰が作るか |
| --- | --- | --- |
| `/booktracker/db/password` | DB のパスワード | `infra` の Terraform（作るたびに新しくなる） |
| `/booktracker/rails/secret_key_base` | Rails の秘密の鍵 | `infra/persistent` の Terraform（一度だけ） |
| `/booktracker/owner/login_id` | ログインの ID | ユーザー（下の「最初に1回だけやること」の 4） |
| `/booktracker/owner/password` | ログインのパスワード（12文字以上） | ユーザー（同上） |
| 楽天 API のキー | | 楽天に切り替えるときに決める（今の NDL サーチはキーが要らない） |

**DB のパスワードと Rails の秘密の鍵は、state ファイル（`terraform.tfstate`）にも plan の画面にも残らない。** 実行している間だけ持つ乱数（ephemeral）を、書き込むだけで記録しない項目（write-only の `value_wo`・`password_wo`）に渡している。RDS には、パラメータストアに置いた値を読み直して渡すので、新しく作る途中で失敗してやり直しても食い違わない。state には自宅の IP などが残るので、人に渡したり、貼り付けたりしない。

値を作り直すときは、番号を1つ上げて apply する（番号が同じ間は書き込み直されない）。

| 作り直すもの | 上げる番号 |
| --- | --- |
| DB のパスワード | `rds.tf` の `db_password_version`（ふだんは、作業のたびに作り直されるので要らない） |
| Rails の秘密の鍵 | `persistent/secrets.tf` の `secret_key_base_version`（ログイン中の状態はすべて切れる） |

番号を上げるときに知っておくこと:

- **パラメータだけが作り直されると、RDS と食い違う**（手で消した、`-replace` した、など）。plan で `aws_ssm_parameter.db_password` が作成や作り直しになっていて、RDS に変更が無いときは、番号も上げてから apply する
- 番号を上げた apply が途中で失敗すると、やり直しても差が出ないことがある。食い違ったとき（パラメータの値を手で書き換えたときも。Terraform は気づかない）は、もう一度番号を上げて apply すれば、そろい直す。食い違いには、載せるときに DB につなげない（Access denied）ことで気づく
- 動かしている間に上げたら、`scripts/aws/deploy.ps1` を打つ（Rails は起動するときにしか値を読まない）
- パラメータのタグ以外（説明など）を変えるときも、番号を上げる（上げないと apply が失敗する見込み）。Rails の秘密の鍵では、鍵も新しくなる
- 一度 apply したあとは、plan のときにも DB のパスワードを読み直す（画面には出ない）。`TF_LOG` を付けると通信の中身が記録されうるので、付けない

---

## 最初に1回だけやること

### どこで打つか

| 場所 | 開き方 | そこでやること |
| --- | --- | --- |
| **PowerShell 7（エディタの外）** | スタートメニューで「PowerShell 7」を検索して開き、最初に `cd <このリポジトリのフォルダ>` を打つ | この文書の `powershell` のコマンド |
| **ブラウザ** | AWS のコンソールに管理者として入り、右上のリージョンを**東京**にする | コンソールの操作 |

アクセスキー、MFA の6桁、自分の IP、アカウント ID（12桁の数字）は、AI との会話に貼らない。

### 0. 予算を確かめる（ブラウザ）

コンソールのいちばん上の検索欄に `Budgets` と入れて開き、$5 の予算があって、通知先に自分のメールアドレスが入っていることを確かめる。

### 1. 自分の IP を書いたファイルを作る

自分の IP を調べる:

```powershell
(Invoke-WebRequest -Uri https://checkip.amazonaws.com -UseBasicParsing).Content.Trim()
```

見本をコピーして、`my_ip_cidr` を「調べた IP/32」に書き換える:

```powershell
Copy-Item infra/terraform.tfvars.example infra/terraform.tfvars   # すでにあるときは打たない（上書きされる）
notepad infra\terraform.tfvars
```

`terraform.tfvars` は `.gitignore` に入っているので、コミットされない。**家の IP は変わることがある。** ページが開けなくなったら、調べ直して書き換え、apply し直す。IP は画面に出ないようにしてあるので、apply の一覧には `(sensitive value)` とだけ出る。

### 2. 準備（init）

```powershell
terraform -chdir=infra/persistent init
terraform -chdir=infra init
```

AWS プロバイダをダウンロードする。AWS には何も作らない。どちらも `Terraform has been successfully initialized!` と出れば成功。

### 3. 作業者ユーザーと、読み取り専用のロールを作る

このアプリ専用のものを作る。鍵は1本で、**その鍵だけでは読むことしかできず、書き込むには MFA（スマホの6桁の数字）が要る**。

| 名前 | 種類 | できること | 使う人 |
| --- | --- | --- | --- |
| `booktracker-worker` | IAM ユーザー | MFA があれば作る・消す。無ければ下のロールに入るだけ | 人 |
| `ai-booktracker-readonly` | IAM ロール | 読むだけ。秘密の値と DB のバックアップは読めない | AI |

AWS の操作は、人が管理者としてコンソールで行う（鍵と MFA の値は、AI との会話に貼らない）。下の 7 の `aws configure` と、MFA の6桁を入れるスクリプトは、**エディタ（Cursor）の外で開いた PowerShell** で打つ。エディタの中のターミナルは、打った内容や画面の表示を AI が読める可能性があるため。開くのは **PowerShell 7（`pwsh`）**。Windows に最初から入っている PowerShell 5.1（`powershell`）では、スクリプトが構文エラーになる。

ポリシーとロールの説明の欄は、空でもよい。書くなら、日本語は使えないので次の英文にする（**ポリシーの説明は、作った後から変えられない**）。

| どれ | 説明の例 |
| --- | --- |
| ポリシー `booktracker-worker-policy` | `Permissions for booktracker-worker. Changes require MFA.` |
| ロール `ai-booktracker-readonly` | `Read-only role for AI. Secrets and DB backups are denied.` |

1. **ポリシー**：IAM → ポリシー → ポリシーの作成 → JSON に [iam/booktracker-worker-policy.json](iam/booktracker-worker-policy.json) を貼る → 名前は `booktracker-worker-policy`
2. **ユーザー**：IAM → ユーザー → ユーザーの作成 → 名前は `booktracker-worker`（コンソールのアクセスは付けない）→ ポリシーを直接アタッチし、`PowerUserAccess` と `booktracker-worker-policy` の2つを選ぶ
3. **MFA**：そのユーザーの「セキュリティ認証情報」→ MFA デバイスの割り当て → **デバイス名は `booktracker-worker`**（スクリプトがこの名前を使う）→ 認証アプリ
4. **アクセスキー**：同じ画面の「アクセスキーを作成」→ 用途はコマンドライン → 次の 7 で登録する
5. **ロール**：IAM → ロール → ロールを作成 → カスタム信頼ポリシーに [iam/ai-booktracker-readonly-trust.json](iam/ai-booktracker-readonly-trust.json) を貼り、`111122223333` を自分のアカウント ID に変える → `ReadOnlyAccess` を付ける → 名前は `ai-booktracker-readonly`
6. **禁止**：そのロール → 許可を追加 → インラインポリシーを作成 → JSON に [ai-readonly-deny.json](ai-readonly-deny.json) を貼る → 名前は `booktracker-deny-secrets`。このファイルを直したら、ロールにも貼り直す
7. **鍵の登録**：エディタの外の PowerShell で `aws configure --profile booktracker`。`Default region name` は `ap-northeast-1`、`Default output format` は何も入れずに Enter。AWS skills や MCP server を入れるか聞かれたら `No`
8. **読み取り用のプロファイル**：`%USERPROFILE%\.aws\config` をメモ帳で開き、`booktracker-readonly` を次の形にする

```ini
[profile booktracker-readonly]
role_arn = arn:aws:iam::<アカウント ID>:role/ai-booktracker-readonly
source_profile = booktracker
region = ap-northeast-1
```

**補足（打ち方）**

- 1・5・6 で貼る JSON は、PowerShell でクリップボードに入れると間違いが少ない：`Get-Content -Raw -Encoding utf8 <ファイル> | Set-Clipboard`
- 7 で聞かれる2つのキーは、4 の画面からコピーする。シークレットキーはその画面でしか見られないので、登録が終わるまで開いておく。CSV はダウンロードしない
- 8 のあと、`aws sts get-caller-identity --profile booktracker-readonly --query Arn --output text` の結果に `assumed-role/ai-booktracker-readonly` が含まれれば成功（この行にはアカウント ID が入るので、貼らない）

AI の読み取りと plan は、`booktracker` の鍵を使って `ai-booktracker-readonly` に切り替えて行う（MFA が要らないのは、この切り替えだけ）。

禁止しているもの:

| 読めなくなるもの | 理由 |
| --- | --- |
| `/booktracker/` のパラメータの値 | DB のパスワード、Rails の秘密の鍵、ログインの ID とパスワードが入る |
| パラメータをパスでまとめて読む操作（すべてのパス） | 上の階層を指定すると、下の階層の禁止をすり抜けるため |
| `booktracker-data-…` の `backups/` の中身 | DB のバックアップ（本のデータとログインの情報）が入る |

この禁止と MFA の必須は、**このアプリ専用のユーザーとロールにだけ効く**。同じアカウントのほかのアプリの鍵とロールは対象外で、`ReadOnlyAccess` を持つ共用の読み取り専用ロールからは、上の値とバックアップを今も読める（権限の試算で確認）。そのロールに入れる鍵が同じ PC で有効なら、AI からも届く。今は、そのロールに入れるユーザーの鍵を無効にしているので、そのままにする（2026-12-27 決定。ほかのアプリで鍵を有効に戻すと、また届く）。

禁止すると、実物を読み直す plan は失敗する。そのため AI は `-refresh=false`（実物を読み直さず、記録をもとに予定を出す）を付ける。コンソールで手で変えた分のずれは、この plan では分からない。`infra` を動かしている間は、DB のパスワードの読み直しで失敗する（2026-12-30 に確かめた）ので、その間の plan は人が打つ。

### 4. ログインの ID とパスワード

AWS のアプリにログインする ID とパスワードを、人が AWS のコンソールでパラメータストアに入れる。`start.ps1` と `deploy.ps1` は、この値を読んでログインするユーザーを作る（`owner:setup`）。無いと、途中で失敗する。Terraform では作らない（作るには、値を変数のファイルなどで Terraform に渡すことになるため）。

**値の決まり**

| 対象 | 決まり |
| --- | --- |
| ID とパスワード | **手元の開発用（`.env` の `OWNER_LOGIN_ID`・`OWNER_PASSWORD`）とは別の値にする。** 開発用の値は、テストの記録などに残ったり、AI の目に触れたりしうる。同じにすると、そこから本番にログインできる |
| ID とパスワード | 推測されにくい値にする（`admin`、`owner`、名前などにしない） |
| ID とパスワード | 半角の英数字と記号にする（日本語は、AWS での受け渡しを確かめていない）。前後の空白と改行を入れない（ログイン画面は ID の前後の空白を取り除くので、入れるとログインできなくなる）。`{{…}}` の形は入れられない（AWS の制限） |
| ID | **ログインするユーザーを最初に作ったとき（最初の `start.ps1`）に決まる。そのあとは変えない。** 変えると、載せる作業が `owner:setup` で止まり、アプリは止まったままになる。元の ID に戻して `deploy.ps1` を打てば直る。本当に別の ID にするには、DB を直接直す（DB はバックアップから書き戻すので、作り直しても残る） |
| パスワード | 12文字以上、72文字まで。ID と一緒に、パスワード管理ソフトかブラウザのパスワード保存機能に控える。ほかのサービスと同じものを使わない |

**パスワードの作り方**（パスワード管理ソフトを使わない場合）。次のコマンドは、20文字を作ってクリップボードに入れる（画面には出ない。`-Count` を変えれば長さを変えられ、56 が上限）。

```powershell
-join ([char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789' | Get-SecureRandom -Count 20) | Set-Clipboard
```

ブラウザに控えるときは、アドレス欄に `chrome://password-manager/passwords`（Edge は `edge://wallet/passwords`）と入れて「追加」を押し、サイトは控え用の仮の名前（`booktracker.example`）にする。アプリの URL は作るたびに変わるので、自動入力は効かない。

**値は、AI との会話に貼らない。** 画面を AI が読める状態（ブラウザを操作させているなど）で入力しない。

**暗号化されるのは「値」だけ。** 名前・説明・タグは暗号化されず、AI の読み取り専用の鍵からも見える。説明とタグには何も書かない（値はもちろん、ヒントになる言葉も書かない）。

**手順**（2つのパラメータを、同じやり方で作る）

1. AWS のコンソールに管理者として入り、右上のリージョンが**東京（ap-northeast-1）**になっていることを確かめる
2. 上の検索欄で `Systems Manager` を開き、左のメニューの「パラメータストア」→「パラメータの作成」
3. 次のように入れて作る

| 欄 | 入れるもの |
| --- | --- |
| 名前 | 1つ目は `/booktracker/owner/login_id`、2つ目は `/booktracker/owner/password`（この形のまま。違うと読めない） |
| 説明 | **空のまま** |
| 利用枠 | 標準（無料） |
| タイプ | **安全な文字列（SecureString）**（最初に選ばれている「文字列」のままにしない） |
| KMS のキー | 現在のアカウントの `alias/aws/ssm`（最初から選ばれているもの） |
| データ型 | `text`（最初のまま） |
| 値 | 上の決まりに合う ID、またはパスワード |
| タグ | **付けない** |

4. **暗号化されたかを確かめる。** パラメータの一覧で、2つの名前が出て、**タイプが2つとも SecureString** であること。「文字列（String）」で作っても、名前は一覧に出るので、タイプまで見る。載せる作業（`start.ps1`・`deploy.ps1`）も、SecureString でなければ、ログインするユーザーを作らずに止まる。ただし、`start.ps1` では料金が始まった後で止まるので、登録の直後に確かめる
5. AI にも、名前・タイプ・KMS のキーを確かめてもらう（値は読めないようにしてある）

**タイプを間違えたとき**は、コンソールでは変えられないので、そのパラメータを削除し、30秒以上待ってから、同じ名前で作り直す。削除すると、過去の版の値も消える。パスワードは、念のため新しいものにする。載せる作業が止まっていた場合は、作り直したあとに `deploy.ps1` を打つ。

**名前を間違えて作ったとき**は、間違えた方を必ず削除する。AI に値を読ませない設定は、`/booktracker/` の下にしか効かない。そこに入れたパスワードは使わず、新しいものにする。

**パスワードを変えるとき**は、同じ画面でパラメータの値を編集し、動かしている間なら `deploy.ps1` を打つ（消してある間なら、次の `start.ps1` で入る）。ログイン中の状態はすべて切れる。`deploy.ps1` は手元のアプリも組み立てて載せるので、main を最新にして、変更の無い状態で打つ。

---

## 使い方

コマンドは、リポジトリのいちばん上のフォルダで打つ。`-chdir=infra` は「infra フォルダで実行する」という意味。

| やりたいこと | コマンド | 誰が打つか | AWS を変えるか |
| --- | --- | --- | --- |
| 書き方を整える | `terraform -chdir=infra fmt` | AI | 変えない |
| 誤りを調べる | `terraform -chdir=infra validate` | AI | 変えない |
| 作る予定の一覧を見る | `terraform -chdir=infra plan` | 人。AI は `-refresh=false` を付けて、読み取り専用の鍵で | 変えない |
| **作る** | `terraform -chdir=infra apply` | **人**（作業者の鍵で） | **変える。料金が始まる** |
| **消す** | `terraform -chdir=infra destroy` | **人**（作業者の鍵で） | **変える** |

`infra/persistent` も、`-chdir=infra/persistent` にして同じように使う。persistent の S3 バケットは、destroy しようとしてもエラーで止まるようにしてある（中のデータを守るため）。

どの鍵（プロファイル）を使うかは、次のように指定する:

```powershell
# 人が apply / destroy するとき（エディタの外の PowerShell 7 で。MFA の6桁を聞かれる。鍵はこの画面にだけ残るので、終わったら閉じる）
./scripts/aws/login.ps1
terraform -chdir=infra/persistent apply

# AI が plan するとき
$env:AWS_PROFILE = "booktracker-readonly"
terraform -chdir=infra plan -refresh=false
```

`apply` と `destroy` は、実行する内容の一覧を表示してから「本当に実行するか」を聞いてくる。一覧を読んでから `yes` と入力する。**一覧に「destroy」や「replace（作り直し）」が出ていたら、いったん止めて中身を確かめる。**

作業の始めと終わりは、下の「作業の始めと終わり」のスクリプトを使う。`terraform destroy` を直接打つと、DB が S3 に退避されずに消える。

---

## 作業の始めと終わり（scripts/aws）

コマンドは、リポジトリのいちばん上のフォルダで、人が打つ（AI は実行しない。apply・destroy と S3 への書き込みを含むため）。Docker（Docker Desktop）を起動しておく。打つのは、エディタの外で開いた PowerShell（上の 3）。3つのスクリプトは、始めに MFA の6桁の数字を聞き、2時間使える一時的な鍵をそのスクリプトの中だけで使う。

| やりたいこと | コマンド | 中でしていること |
| --- | --- | --- |
| **作業を始める** | `pwsh scripts/aws/start.ps1` | apply → サーバーの準備を待つ → S3 にアプリが無ければ組み立てて置く → アプリのファイルを置く → DB が空なら S3 のバックアップから書き戻す → マイグレーション → ログインのユーザーを合わせる → 起動 |
| 途中でアプリを入れ替える | `pwsh scripts/aws/deploy.ps1` | PC で組み立てる → S3 に置く → EC2 で入れ替える（サーバーと DB はそのまま）。AWS に何も無いときは、S3 に置くところまで |
| **作業を終える** | `pwsh scripts/aws/stop.ps1` | Rails を止める → DB を S3 に退避して検査する → 成功したときだけ destroy |

### 1回の作業の流れ

打つのは、エディタの外の PowerShell 7（`cd <このリポジトリのフォルダ>` のあと）。

1. Docker Desktop を起動する（起動していないと、料金が始まった後で止まる）
2. **前に AWS に置いたあとでアプリを直したとき**は、先に `pwsh scripts/aws/deploy.ps1`（main を最新にして、変更の無い状態で打つ）。`start.ps1` は S3 に前のアプリがあればそれを使うので、打たないと直す前のアプリが起動する。AWS に何も無いときの `deploy.ps1` は、S3 に置くところまで
3. `pwsh scripts/aws/start.ps1`
   - MFA の6桁は、認証アプリの `booktracker-worker` の数字。一度使った数字は使えないので、切り替わってから入れる
   - 作る一覧の最後が `24 to add, 0 to change, 0 to destroy` なら `yes`（数は、設計図を直すと変わる）
   - バックアップがあるときは「DB を書き戻しました。件数も退避したときと一致しています。」と出る
4. 表示された URL を開く。IP は作るたびに変わる。スマホは自宅の Wi-Fi につなぐ（モバイル回線では開けない）
5. 途中でアプリを入れ替えるときは `pwsh scripts/aws/deploy.ps1`
6. **ログインしたまま** `pwsh scripts/aws/stop.ps1` → 消す一覧が `24 to destroy` なら `yes` → 「消しました」と出れば終わり

### 組み立て方

- **Rails**：EC2 と同じ版の Amazon Linux の Docker（[scripts/aws/build/](../scripts/aws/build/)）の中で、本番で使う gem を組み立て、Rails のソースと一緒に固める。EC2 では広げて起動するだけ（要件定義書 7.4）
- **画面**：PC で `npm run build` した静的なファイル（`frontend/out`）
- **DB の退避と復元の道具**：RDS と同じ版の MySQL 公式の `mysql` と `mysqldump`。公式の Docker イメージ（`mysql:<variables.tf の db_engine_version>`）から取り出し、Rails と一緒に運ぶ。Amazon Linux の標準のパッケージには MariaDB のものしかなく、MySQL とは別の製品なので使わない
- コミットしていない変更も含めて組み立てる（S3 の記録に `+dirty` と残る）。`.env` など Git から外したファイルは運ばない

### 版のずれを防ぐ仕組み（要件定義書 7.4）

- **組み立てるとき**：Amazon Linux の最新の版と、そこで入れられる Ruby の版を表示する。新しい版が出ていても止めない（上げるときは `.amazon-linux-version` を書き換え、EC2 も作り直す）
- **EC2 で入れ替えるとき**：組み立てたときの Amazon Linux と Ruby の版を、EC2 の版と比べる。違えば入れ替えずに止める（`DEPLOY_VERSION_MISMATCH`）

### DB の退避と書き戻し

- S3 の `backups/latest.sql.gz`（中身）と `backups/latest.json`（表ごとの件数と、チェックサム）。最新と1つ前の2世代が残る（`infra/persistent/main.tf`）
- **退避**（stop.ps1）：前回1件以上あった表が 0 件になっていたら、止めて確認を求める（書き戻しに失敗した空の DB を退避して、良いバックアップを押し出さないため）
- **書き戻し**（start.ps1）：DB に表が1つでもあれば書き戻さない。取り出したファイルのチェックサムと、書き戻した後の表ごとの件数を確かめる。途中で失敗したら、作りかけの表を消して空に戻す（MySQL は表の作成を取り消せないため）
- **マイグレーションの前の写し**（deploy.ps1）：DB の形を変えるときは、直前に DB の写しを EC2 の `/var/lib/booktracker/before-migrate.sql.gz` に取る。マイグレーションが途中で失敗したら、Session Manager で EC2 に入り、DB の表をすべて消してから、この写しを `mysql` で書き戻す（細かい手順は、必要になったときに Claude が用意する）。写しは次のマイグレーションで上書きされ、EC2 を消すと一緒に消える

### RDS への接続

暗号化し、相手が本物の RDS かを証明書で確かめる（`VERIFY_IDENTITY`）。確かめに使う RDS の証明書の束は、載せるスクリプトが AWS の公式の配布元（`truststore.pki.rds.amazonaws.com`）から取って、EC2 の `/etc/booktracker/rds-ca.pem` に置く。Rails（`backend/config/database.yml`）と、退避の道具の両方で使う。

### 確かめたこと（M1-11、2026-12-30、実物の AWS）

- `start.ps1`・`deploy.ps1`・`stop.ps1` が通る。2回目の `start.ps1` で、バックアップから書き戻され、件数が一致する
- RDS（`db.t3.micro`、MySQL 9.7.4）に、証明書を確かめる形（`VERIFY_IDENTITY`）でつながる。EC2（`t3.micro`）で Rails が起動する
- apply し直しても、`plan` に差が出ない。MFA の一時的な鍵で、作る・消すところまで通る
- `stop.ps1` のあと、サーバー、DB、DB の写し、ディスク、固定 IP は残らない
- 読み取り専用の鍵の禁止が効く。AI の `plan -refresh=false` は、サーバーを消してある間は通り、動かしている間は「明示的な拒否」で失敗する
- state に、DB のパスワード、Rails の秘密の鍵、ログインのパスワードの値が入っていない（確かめ方は下）
- nginx のエラーの記録に、接続元の IP と、`?` 以降も含む URL が残る（要件定義書 7.6）
- PC と Pixel 9 で、ログイン、サイドメニュー、表示の色、重ねて開くページが動く

**state に秘密の値が無いことの確かめ方**（動かしている間に、人が打つ。値は表示しない）

```powershell
./scripts/aws/login.ps1
$files = Get-ChildItem infra, infra\persistent -File -Filter 'terraform.tfstate*'
"調べるファイル: $($files.Count) 個"   # 2 以上であること（0 だと、調べずに「入っていません」になる）
$state = ($files | Get-Content -Raw) -join ''
foreach ($n in '/booktracker/db/password', '/booktracker/rails/secret_key_base', '/booktracker/owner/password') {
  $v = aws ssm get-parameter --name $n --with-decryption --region ap-northeast-1 --query Parameter.Value --output text
  if ($LASTEXITCODE -ne 0 -or -not $v) { "$n : 読めませんでした"; continue }
  "$n : " + $(if ($state.Contains($v)) { '入っています' } else { '入っていません' })
}
$v = $null; $state = $null
```

値に記号（`"`、`\`、`<` など）があると、state の中では別の書き方になり、見つけられないことがある（今の作り方の値は英数字だけ）。終わったら画面を閉じる。

### まだ確かめていないこと

- 番号（version）を上げて、DB のパスワードや Rails の秘密の鍵を作り直すこと
- RDS が夜間の停止で止まっているときの `start.ps1`
- 実際の請求の金額
- コンソールの Session Manager でサーバーに入ること（2026-12-30 に試したときは、画面が開かなかった。原因は調べていない。記録を見るだけなら、下の「知っておくこと」の形で足りる）
- ログインの記録（`sessions`）が 0 件のときの `stop.ps1`。コードの作りでは、前回の退避で1件以上あって今が 0 件だと、件数の確認で止まる。パスワードを変えて `owner:setup` が記録を消したあと、ログインし直さずに打つと起きる。表示された表が `sessions` だけなら、本のデータは残っているので `YES` でよい（データは失われないので、直さないと決めた。2026-12-30）
- 何もしない状態でのアラームによる EC2 の終了

---

## 知っておくこと

- **state ファイル**（`terraform.tfstate`）は、Terraform が「何を作ったか」を覚えておくファイル。各フォルダにでき、`.gitignore` 済み。**消すと destroy できなくなる**ので、手で消さない
- **Amazon Linux の版は固定している**（[.amazon-linux-version](../.amazon-linux-version)）。上げるときはこのファイルを書き換える。Rails の部品を組み立てる Docker（`scripts/aws/build/`）も同じファイルを読む。同じ番号の Amazon Linux には、Linux カーネルの版の違うイメージが並んでいるので、カーネルの版は `variables.tf` の `kernel_version` で選ぶ
- **1時間ほぼ何もしないと、EC2 は自動で終了する**（`alarm.tf`。CPU 使用率が 2% 未満の状態が1時間続くと当たる。自分1人の使い方では、画面を使っている最中でも当たりうる）。そのときはメールが届く。**RDS は終了されずに動き続ける**（料金がかかる）。気づいたら、`terraform destroy` を直接打たずに、`scripts/aws/start.ps1` でサーバーを作り直してから `scripts/aws/stop.ps1` を打つ（直接 destroy すると、DB が S3 に退避されないまま消える）。RDS が夜間の停止で止まっていると、`start.ps1` は DB につなげず途中で失敗する見込み（未確認）。そのときも、続けて `stop.ps1` を打てば、RDS を起動してから退避する（`start.ps1` が出す「空の DB を退避しようとして…」の案内は、この場合は当てはまらない）
- **SSH の入口は開けていない。** サーバーに入るのは Session Manager だけ
- **サーバーの中の記録を見る**には、コンソールに入らなくても、エディタの外の PowerShell 7 で次のように命令を送れる（人が打つ）

  ```powershell
  . ./scripts/aws/lib.ps1
  Start-MfaSession
  $r = Invoke-OnServer -Out (Get-InfraOutputs) -Bare -Body 'tail -n 20 /var/log/nginx/error.log | sed -E "s/[0-9]{1,3}(\.[0-9]{1,3}){3}/x.x.x.x/g; s/\?[^ \"]*/?.../g"; tail -n 20 /var/log/booktracker/rails.log'
  $r.Output
  ```

  **送った命令の出力は、AWS の実行の記録に最大30日残り、AI の読み取り専用のロールの権限でも読める**（今はフックが止めている）。そのため、nginx の記録の IP と `?` 以降は、上のようにサーバーの中で伏せてから出す。秘密の値やアクセス元が出る命令は、そのまま送らない
- **HTTPS は当面使わない**（要件定義書 7.4）。セキュリティグループで開けているのは 80番だけ
- **エラーの記録**は、Rails が `/var/log/booktracker/rails.log` に書き、CloudWatch エージェントが `/booktracker/rails` に送る。nginx のアクセスの記録は残さない
