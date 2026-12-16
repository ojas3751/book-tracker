# infra（Terraform）

このアプリを AWS の上で動かすための、**サーバーやネットワークの設計図**。Terraform という道具が、この設計図のとおりに AWS の上へ作ったり、消したりする。

> **いまは M1-9（設計図を書いた）まで。** まだ AWS には何も作っていない。載せるスクリプト（作業の始めと終わり、DB の退避と復元、アプリの入れ替え）は M1-10、実際に AWS に置いて確かめるのは M1-11（[実装計画](../docs/implementation-plan.md) の 3.6.1）。構成を決めた理由は [要件定義書](../docs/requirements.md) の 7.4。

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

動かしている間の料金は、約 $0.05/時の見込み（未確認。M1-11 で確かめる）。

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

AWS に作るものの名前は `booktracker-` で始める（パラメータストアは `/booktracker/`）。作業者ユーザーが作ってよいロールは名前の先頭で限っているので、**最初に apply する前に、その許可に `booktracker-` を足す**（M1-11。足す内容は Claude が用意する）。

| パラメータストアの名前 | 中身 | 誰が作るか |
| --- | --- | --- |
| `/booktracker/db/password` | DB のパスワード | `infra` の Terraform（作るたびに新しくなる） |
| `/booktracker/rails/secret_key_base` | Rails の秘密の鍵 | `infra/persistent` の Terraform（一度だけ） |
| `/booktracker/owner/...` | ログインの ID とパスワード | ユーザー（M1-11。名前は M1-10 で決める） |
| 楽天 API のキー | | M2 で決める |

**DB のパスワードと Rails の秘密の鍵は、state ファイル（`terraform.tfstate`）にそのまま書かれる。** state を人に渡したり、貼り付けたりしない。

---

## 最初に1回だけやること

### 1. 自分の IP を書いたファイルを作る

自分の IP を調べる:

```powershell
(Invoke-WebRequest -Uri https://checkip.amazonaws.com -UseBasicParsing).Content.Trim()
```

見本をコピーして、`my_ip_cidr` を「調べた IP/32」に書き換える:

```powershell
Copy-Item infra/terraform.tfvars.example infra/terraform.tfvars
```

`terraform.tfvars` は `.gitignore` に入っているので、コミットされない。**家の IP は変わることがある。** ページが開けなくなったら、調べ直して書き換え、apply し直す。IP は画面に出ないようにしてあるので、apply の一覧には `(sensitive value)` とだけ出る。

### 2. 準備（init）

```powershell
terraform -chdir=infra/persistent init
terraform -chdir=infra init
```

AWS プロバイダをダウンロードする。AWS には何も作らない。

---

## 使い方

コマンドは、リポジトリのいちばん上のフォルダで打つ。`-chdir=infra` は「infra フォルダで実行する」という意味。

| やりたいこと | コマンド | 誰が打つか | AWS を変えるか |
| --- | --- | --- | --- |
| 書き方を整える | `terraform -chdir=infra fmt` | AI | 変えない |
| 誤りを調べる | `terraform -chdir=infra validate` | AI | 変えない |
| 作る予定の一覧を見る | `terraform -chdir=infra plan` | AI（読み取り専用の鍵で） | 変えない |
| **作る** | `terraform -chdir=infra apply` | **人**（作業者の鍵で） | **変える。料金が始まる** |
| **消す** | `terraform -chdir=infra destroy` | **人**（作業者の鍵で） | **変える** |

`infra/persistent` も、`-chdir=infra/persistent` にして同じように使う。persistent の S3 バケットは、destroy しようとしてもエラーで止まるようにしてある（中のデータを守るため）。

どの鍵（プロファイル）を使うかは、コマンドの前に環境変数で指定する:

```powershell
# 人が apply / destroy するとき（作業者の鍵を登録したプロファイルの名前にする）
$env:AWS_PROFILE = "<作業者のプロファイル>"
terraform -chdir=infra apply

# AI が plan するとき
$env:AWS_PROFILE = "booktracker-readonly"
terraform -chdir=infra plan
```

`apply` と `destroy` は、実行する内容の一覧を表示してから「本当に実行するか」を聞いてくる。一覧を読んでから `yes` と入力する。**一覧に「destroy」や「replace（作り直し）」が出ていたら、いったん止めて中身を確かめる。**

作業の始めと終わりは、M1-10 で作るスクリプトを使う予定。`terraform destroy` を直接打つと、DB が S3 に退避されずに消える。

---

## 知っておくこと

- **state ファイル**（`terraform.tfstate`）は、Terraform が「何を作ったか」を覚えておくファイル。各フォルダにでき、`.gitignore` 済み。**消すと destroy できなくなる**ので、手で消さない
- **Amazon Linux の版は固定している**（[.amazon-linux-version](../.amazon-linux-version)）。上げるときはこのファイルを書き換える。Rails の部品を組み立てる Docker（M1-10）も同じファイルを読む。同じ番号の Amazon Linux には、Linux カーネルの版の違うイメージが並んでいるので、カーネルの版は `variables.tf` の `kernel_version` で選ぶ
- **1時間ほぼ何もしないと、EC2 は自動で終了する**（`alarm.tf`）。そのときはメールが届く。**RDS は終了されずに動き続ける**ので、気づいたら destroy する
- **SSH の入口は開けていない。** サーバーに入るのは Session Manager だけ
- **HTTPS は当面使わない**（要件定義書 7.4）。セキュリティグループで開けているのは 80番だけ
- **エラーの記録**は、Rails が `/var/log/booktracker/rails.log` に書き、CloudWatch エージェントが `/booktracker/rails` に送る。nginx のアクセスの記録は残さない
