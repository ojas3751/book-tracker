# AWS と Terraform について、AI に実行させない操作をブロックする。
# - Terraform：下の $tfAllowed にあるサブコマンド（書き方の確認や plan など）だけを通し、ほかは止める
# - AWS のコマンド：読み取りだけを通し、作る・変える・消す・秘密の値を表示するものは止める
# - 読み取り専用以外のプロファイルの使用、認証情報の直接指定
# - 秘密情報の入ったファイル（~/.aws の中、Terraform の state と tfvars）を扱うこと
#
# 「危ないものを並べて止める」のではなく「通してよいものを並べて、ほかは止める」形にしている。
# 並べ忘れたときに、通ってしまうのではなく、止まる側に倒れるようにするため。
#
# AI が使ってよいのは、読み取り専用のロールに切り替えるプロファイル（下の $readonlyProfile）だけ。
#
# settings.json の deny は「コマンドの先頭一致」なので、`terraform -chdir=infra apply`
# のように途中にオプションが挟まるとすり抜ける。こちらはコマンド全体を調べる本命の歯止め。
#
# 限界：調べるのはコマンドの文字だけなので、次のものは止められない。うっかりを防ぐ仕組みであって、
# 最後の歯止めは、AI に書き込みのできる鍵を使わせないこと（読み取り専用のロール）。
# - コマンドの名前そのものを変数や別名に入れる、文字をつなげて組み立てる
# - 別のスクリプトのファイルに書いて、それを実行する
# 逆に、文章（コミットの説明など）に止める対象の文字が入っていても止まる。そのときは文章をファイルに書いて渡す。
#
# Claude Code の PreToolUse フックとして呼ばれる。
#   exit 0 -> そのまま実行を許可
#   exit 2 -> 実行をブロックし、stderr の内容を Claude に返す
# 途中でエラーになったときも、素通りさせずに exit 2 で止める（下の trap）。

$ErrorActionPreference = 'Stop'

# 入出力を UTF-8 に固定する（日本語のメッセージが文字化けしないように）
$utf8 = New-Object Text.UTF8Encoding $false
try { [Console]::OutputEncoding = $utf8 } catch { }

function Deny([string]$reason) {
    $err = [Console]::OpenStandardError()
    $bytes = $utf8.GetBytes($reason + "`n")
    $err.Write($bytes, 0, $bytes.Length)
    $err.Flush()
    exit 2
}

trap { Deny "[ブロック] guard-aws.ps1 がコマンドを調べる途中でエラーになったため、止めました: $_" }

# --- 入力（フックのペイロード）を読む -------------------------------------
# JSON として読めなくても素通りさせず、受け取った文字全体を調べる
$reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), $utf8)
$raw = $reader.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }

$raw = $raw.Trim().TrimStart([char]0xFEFF).Trim()

$command = $null
try {
    $command = ($raw | ConvertFrom-Json).tool_input.command
} catch {
    $command = $raw
}
if ([string]::IsNullOrWhiteSpace($command)) { $command = $raw }

$readonlyProfile = 'booktracker-readonly'
$ro = [regex]::Escape($readonlyProfile) + '(?![\w.-])'

# 行の継続（PowerShell の ` 、bash の \ ）をつなぎ、文字の間に挟まれた ` を取り除く
$command = $command -replace '[`\\]\r?\n', ' ' -replace '`', ''

# --- コマンドを言葉に分ける -----------------------------------------------
# $name（terraform など）が出てくるたびに、その後ろの言葉の並びを返す。; | & や改行、かっこで区切る。
# 引用符は取り除く（"apply" や ap""ply も apply として調べるため）。
function Get-CommandWords([string]$name) {
    $start = '(?<![\w.-])' + $name + '(?:\.exe)?(?=["'']?(?:[\s,]|$))["'']?'
    $word = '\G[^\S\r\n]*,?[^\S\r\n]*((?:"[^"\r\n]*"|''[^''\r\n]*''|[^\s;|&<>(){},])+)'
    foreach ($m in [regex]::Matches($command, $start, 'IgnoreCase')) {
        $words = @()
        $pos = $m.Index + $m.Length
        while ($true) {
            $w = ([regex]$word).Match($command, $pos)
            if (-not $w.Success) { break }
            $pos = $w.Index + $w.Length
            $text = $w.Groups[1].Value
            if ($text -match '^(["'']).*\s.*\1$') {
                # 全体が引用符で囲まれた言葉は、中も分ける（-ArgumentList "-chdir=infra apply" など）
                $words += @(($text -replace '["'']', '') -split '\s+' | Where-Object { $_ })
            } else {
                $text = $text -replace '["'']', ''
                if ($text) { $words += $text }
            }
        }
        , $words
    }
}

# 文章の中の「terraform で」「aws に」のように、後ろが日本語ならコマンドではない
function Test-Prose([string]$text) { $text -match '^[^\x00-\x7F]' }

# --- Terraform --------------------------------------------------------------
$tfAllowed = 'fmt', 'validate', 'plan', 'init', 'version', 'providers', 'graph', 'output', 'show', 'state', 'metadata', 'modules'

foreach ($words in @(Get-CommandWords 'terraform')) {
    $rest = @($words | Where-Object { $_ -notlike '-*' })
    if ($rest.Count -eq 0 -or (Test-Prose $rest[0])) { continue }
    $sub = $rest[0]

    if ($sub -notin $tfAllowed -or ($sub -eq 'state' -and $rest[1] -notin 'list', 'pull')) {
        Deny @'
[ブロック] AI が実行してよい Terraform のコマンドは、fmt / validate / plan など、実物を変えないものだけです。

apply / destroy などは、課金が始まる・データが消えるといった取り返しのつかない
結果を伴うため、ユーザーが自分で打つ分担にしています。

AI の担当は .tf を書くこと、terraform fmt / validate / plan を実行して結果を読むことです。
実行が必要な場合は、打つべきコマンドをユーザーに伝えて、そこで止まってください。
'@
    }

    if (($sub -eq 'state' -and $rest[1] -eq 'pull') -or
        ($sub -in 'show', 'output' -and ($words -match '^--?(json|raw)'))) {
        Deny @'
[ブロック] Terraform の state の中身をそのまま表示する操作は、AI には実行させません。

state には DB のパスワードや Rails の秘密の鍵が平文で入っていて、表示すると会話のログに残ります。
一覧が見たいときは terraform state list、中身は terraform show（秘密の値は隠れる）を使ってください。
'@
    }
}

# --- AWS のコマンド ---------------------------------------------------------
$awsReadOnly = '^(describe|get|list|head|lookup|simulate|search|filter|batch-get|view|check|validate|estimate)-'
# 読み取りの形をしているが、パスワードや一時的な鍵を返すもの
$awsSecret = 'secret-value|password-data|login-password|authorization-token|session-token|federation-token|credentials|access-token'
# 値を取らないオプション。これ以外の --xxx は、次の言葉を値として読み飛ばす
$awsFlags = '^--(debug|no-[\w-]+|version|cli-auto-prompt|[\w-]+=.*)$'

foreach ($words in @(Get-CommandWords 'aws')) {
    $rest = @()
    for ($i = 0; $i -lt $words.Count; $i++) {
        if ($words[$i] -like '--*') {
            if ($words[$i] -notmatch $awsFlags) { $i++ }
        } elseif ($words[$i] -notlike '-*') {
            $rest += $words[$i]
        }
    }
    if ($rest.Count -eq 0 -or (Test-Prose $rest[0])) { continue }
    $service = $rest[0]
    $op = "$($rest[1])"
    if (($service -eq 'help') -or ($op -eq 'help') -or (Test-Prose $op)) { continue }

    $allowed = switch ($service) {
        's3'        { $op -eq 'ls' }
        'configure' { $op -in 'list', 'list-profiles' }
        'logs'      { $op -match $awsReadOnly -or $op -in 'tail', 'start-query' }
        default     { $op -match $awsReadOnly -or $op -eq 'wait' }
    }
    if (-not $allowed) {
        Deny @'
[ブロック] AI が実行してよい AWS のコマンドは、読み取り（describe- / get- / list- など）だけです。

作る・変える・消す操作は、課金が始まる・取り消せないといった結果を伴うため、ユーザーが実行します。
何をする必要があるのか、打つべきコマンドをユーザーに伝えて、そこで止まってください。
'@
    }

    if ($op -match $awsSecret -or
        ($service -eq 'ssm' -and $op -like 'get-parameter*' -and $command -match 'with-?decr')) {
        Deny @'
[ブロック] 秘密の値を表示する操作は、AI には実行させません。

パスワードや鍵の値を AI が表示すると、会話のログに残ります。
あるかどうかを確かめるだけなら、aws ssm describe-parameters か、--with-decryption を付けない形を使ってください。
'@
    }
}

# --- 読み取り専用以外のプロファイル -----------------------------------------
# --profile の値と、AWS_PROFILE / AWS_DEFAULT_PROFILE に入れる値は、読み取り専用のものを直接書いた形だけを通す。
# 変数で渡す形は、中身が分からないので止める。値を見るだけ（後ろに何も続かない）は通す。
$profileFlag = '(?<![\w-])--profile(?![\w-])(?!["'']?[\s=,]+["'']?' + $ro + ')'
$envName = 'AWS_(?:DEFAULT_)?PROFILE(?![\w])'
$profileEnv = $envName + '(?!["''})]*[^\S\r\n]*(?:[;|&)\r\n]|$|[^\x00-\x7F]))' +
    '(?!["''})]*(?:[\s,=]|-Value\b:?)+["'']?' + $ro + ')'
# 値を先に書く形（Set-Item -Value xxx -Path Env:AWS_PROFILE）
$profileEnvValueFirst = '-Value[\s:]+["'']?(?!' + $ro + ')[^;|\r\n]*' + $envName

if ($command -match $profileFlag -or $command -match $profileEnv -or $command -match $profileEnvValueFirst) {
    Deny @"
[ブロック] AI が使ってよい AWS のプロファイルは $readonlyProfile だけです。

書き込みのできるプロファイルを AI が使うと、AWS 側の読み取り専用ロールという
最後の歯止めが効かなくなります。

--profile $readonlyProfile（または AWS_PROFILE=$readonlyProfile）と、名前を直接書いて実行し直してください。
書き込みが必要な作業なら、打つべきコマンドをユーザーに伝えて、そこで止まってください。
"@
}

# --- 認証情報を環境変数で直接渡すこと、別の設定ファイルに切り替えること -----
if ($command -match '(?<![\w])AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN|SHARED_CREDENTIALS_FILE|CONFIG_FILE)(?![\w])') {
    Deny @'
[ブロック] AWS の認証情報を環境変数で扱う操作は、AI には実行させません。

キーの値を AI が扱うと、会話のログに残るおそれがあります。
AWS へのアクセスは --profile booktracker-readonly だけで行ってください。
'@
}

# --- 秘密情報の入ったファイル -------------------------------------------------
# ~/.aws の中は、ファイルの名前によらず止める（cred* のような書き方も止めるため）
if ($command -match '(?<![\w])\.aws(?![\w-])') {
    Deny @'
[ブロック] AWS の認証情報のフォルダ（~/.aws）を扱う操作は、AI には実行させません。

~/.aws/credentials にはシークレットアクセスキーが平文で入っています。
AI はコマンド経由でプロファイルを使うだけで、キーの中身を知る必要はありません。
プロファイルの名前の一覧は aws configure list-profiles で見られます。
'@
}

if ($command -match '\.tfstate(?![\w])' -or $command -match '\.tfvars(?!\.example)(?![\w])') {
    Deny @'
[ブロック] Terraform の state と tfvars のファイルを扱う操作は、AI には実行させません。

state には DB のパスワードや Rails の秘密の鍵が、tfvars には自宅の IP が、平文で入っています。
何が作られているかは terraform state list で見られます。
'@
}

exit 0
