# AWS と Terraform について、AI に実行させない操作をブロックする。
# - Terraform：下の $tfAllowed にあるサブコマンド（書き方の確認や plan など）だけを通し、ほかは止める
# - AWS のコマンド：下の $awsAllowed にあるサービスと操作（読み取り）だけを通し、ほかは止める
# - 読み取り専用以外のプロファイルの使用、認証情報の直接指定
# - 秘密情報の入ったファイル（~/.aws の中、Terraform の state と tfvars）を扱うこと
# - 手元の秘密の値が入るファイル（.env、Rails の鍵、E2E テストのログインの状態）の中身を読むこと
#   （state と違い、名前が文章に出るだけなら止めない。.env.example と、Git で公開している frontend/.env.development は読める）
#
# Terraform と AWS の操作は「危ないものを並べて止める」のではなく「通してよいものを並べて、ほかは止める」形にしている。
# 並べ忘れたときに、通ってしまうのではなく、止まる側に倒れるようにするため。
# 秘密情報の入ったファイルの読み取りは、この形にできない（Get-Content や検索は普段の作業で使う）ので、
# 危ない読み方を見つけて止める。知らない書き方は、通る側に倒れる。
# 読み取りの操作で、必要なのに止まるものがあれば、秘密の値を返さないことを確かめてから $awsAllowed に足す。
#
# AI が使ってよいのは、読み取り専用のロールに切り替えるプロファイル（下の $readonlyProfile）だけ。
# そのロールには、このアプリのパラメータの値と DB のバックアップを読むことの禁止を付けている（infra/ai-readonly-deny.json）。
# ほかのアプリの値は読めてしまう。このフックが止めるのはパラメータの値の復号（--with-decryption）だけで、
# 暗号化していない値（String のパラメータ）は通る。
#
# settings.json の deny は「コマンドの先頭一致」なので、`terraform -chdir=infra apply`
# のように途中にオプションが挟まるとすり抜ける。こちらはコマンド全体を調べる本命の歯止め。
#
# コマンドと文章の見分け方：PowerShell の構文として読み、terraform や aws を「コマンドとして」呼んでいるところを調べる。
# 検索の語や、コミット・PR の文章に terraform や aws が入っているだけなら通す（$textTools）。
# 別のシェルなどに文字を渡して実行させる形（$launchers）と、構文として読めないものは、文字全体を調べる。
#
# 限界：調べるのはコマンドの文字だけなので、次のものは止められない。うっかりを防ぐ仕組みであって、すべては防げない。
# - 文字をつなげて組み立てる、コマンドに別名を付ける
# - 別のスクリプトのファイルに書いて、それを実行する
# - aws コマンドを使わずに AWS を操作する（Python の部品や、AWS の PowerShell 用の部品など）
# - 秘密情報の入ったファイルを、別の場所に移してから読む
# - 秘密情報の入ったファイルの一覧を、自作の関数や、このフックの知らないコマンドに渡して読む
# - 秘密情報のあるフォルダの場所を、中身の分からない変数（関数の引数や、コマンドの結果を入れたもの）で渡して読む
# - bash の for や while など、PowerShell の構文として読めない書き方の中で読む（一部だけ止める）
# - コンテナの中で読む（docker compose exec api cat …）、.env の値を表示するコマンド（docker compose config など）
# - python や node の -e、switch -File、docker run --env-file のように、ほかの道具やオプションにファイルを渡して読む
# - 手元の秘密のファイルを、. ./.env や $(<.env) で読み込む、cd のあとに < で渡す、$(…) を含むパスで指す
#
# Claude Code の PreToolUse フックとして呼ばれる。
#   exit 0 -> そのまま実行を許可
#   exit 2 -> 実行をブロックし、stderr の内容を Claude に返す
# 途中でエラーになったときも、素通りさせずに exit 2 で止める（下の trap）。
# このスクリプトが起動できない・時間切れになるときは、settings.json の onFailure: block で止める
# （Claude Code 2.1.295 以降。それより古い版では、そのときだけ素通りする）。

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
$toolName = ''
$cwd = ''
try {
    $payload = $raw | ConvertFrom-Json
    $command = [string]$payload.tool_input.command
    $toolName = [string]$payload.tool_name
    $cwd = [string]$payload.cwd
} catch {
    $command = $raw
}
if ([string]::IsNullOrWhiteSpace($command)) { $command = $raw }

# 文字として調べるときに使う形。行の継続（PowerShell の ` 、bash の \ ）をつなぎ、文字の間に挟まれた ` を取り除く
$plain = $command -replace '[`\\]\r?\n', ' ' -replace '`', ''

$readonlyProfile = 'booktracker-readonly'
$ro = [regex]::Escape($readonlyProfile) + '(?![\w.-])'

# --- 通してよいもの ---------------------------------------------------------
$tfAllowed = 'fmt', 'validate', 'plan', 'init', 'version', 'providers', 'graph', 'output', 'show', 'state', 'metadata', 'modules'

# サービスごとの、通してよい操作（正規表現）。読み取りで、パスワードや鍵などの値を返さないものだけを並べる。
# 例：lambda の list-functions と get-function-configuration は環境変数の値を、s3api の get-object はファイルの中身を返すので、入れない
# ec2 の describe-* のうち、起動時のスクリプト（user data）、VPN の設定、署名付きの URL などを返しうるものは除く。
# ssm は、実行したコマンドの引数や出力を返すもの（list-commands など）が多いので、describe-* とまとめずに1つずつ並べる
$ec2Excluded = 'instance-attribute|launch-template-versions|spot-instance-requests|spot-fleet-requests|vpn-connections|' +
    'bundle-tasks|conversion-tasks|verified-access-trust-providers'
$awsAllowed = @{
    'sts'            = 'get-caller-identity'
    'configure'      = 'list|list-profiles'
    'ec2'            = "(?!describe-(?:$ec2Excluded)$)describe-[\w-]+"
    'rds'            = 'describe-[\w-]+'
    'iam'            = '(get|list|simulate)-[\w-]+'
    'ssm'            = 'describe-(parameters|instance-information|instance-properties|sessions|document)|' +
        'list-(documents|document-versions|tags-for-resource)|' +
        'get-parameters?|get-parameters-by-path|get-parameter-history|get-connection-status'
    's3'             = 'ls'
    's3api'          = 'list-[\w-]+|head-[\w-]+|get-bucket-[\w-]+|get-public-access-block'
    'logs'           = 'describe-[\w-]+|list-[\w-]+|filter-log-events|get-log-events|get-query-results|start-query|tail'
    'cloudwatch'     = '(describe|get|list)-[\w-]+'
    'cloudtrail'     = 'lookup-events|describe-trails|get-trail-status|list-trails'
    'sns'            = '(get|list)-[\w-]+'
    'kms'            = 'describe-key|list-[\w-]+|get-key-policy|get-key-rotation-status'
    'events'         = '(describe|list)-[\w-]+'
    'scheduler'      = '(get|list)-[\w-]+'
    'budgets'        = 'describe-[\w-]+'
    'ce'             = '(get|list)-[\w-]+'
    'pricing'        = 'describe-services|get-[\w-]+|list-[\w-]+'
    'service-quotas' = '(get|list)-[\w-]+'
}
# 値を取らないオプション。これ以外の --xxx は、次の言葉を値として読み飛ばす
$awsFlags = '^--(debug|no-[\w-]+|version|cli-auto-prompt|[\w-]+=.*)$'

# --- 判定：Terraform --------------------------------------------------------
$reasonTf = @'
[ブロック] AI が実行してよい Terraform のコマンドは、fmt / validate / plan など、実物を変えないものだけです。

apply / destroy などは、課金が始まる・データが消えるといった取り返しのつかない
結果を伴うため、ユーザーが自分で打つ分担にしています。

AI の担当は .tf を書くこと、terraform fmt / validate / plan を実行して結果を読むことです。
実行が必要な場合は、打つべきコマンドをユーザーに伝えて、そこで止まってください。
'@

# 文章の中の「terraform で」「aws に」のように、後ろが日本語ならコマンドではない
function Test-Prose([string]$text) { $text -match '^[^\x00-\x7F]' }

function Assert-Terraform([string[]]$words) {
    $rest = @($words | Where-Object { $_ -and $_ -notlike '-*' })
    if ($rest.Count -eq 0 -or (Test-Prose $rest[0])) { return }
    $sub = $rest[0]
    if ($sub -notin $tfAllowed -or ($sub -eq 'state' -and $rest[1] -notin 'list', 'pull')) { Deny $reasonTf }

    if (($sub -eq 'state' -and $rest[1] -eq 'pull') -or
        ($sub -in 'show', 'output' -and @($words -match '^--?(json|raw)').Count)) {
        Deny @'
[ブロック] Terraform の state の中身をそのまま表示する操作は、AI には実行させません。

state には自宅の IP などが入っていて、表示すると会話のログに残ります。
（DB のパスワードと Rails の秘密の鍵は残さない作りですが、実物ではまだ確かめていません。）
何が作られているかは、CLAUDE.md の「決まった書き方」の terraform state list で見てください。足りないときはユーザーに聞いてください。
'@
    }
}

# --- 判定：AWS のコマンド ---------------------------------------------------
$reasonAws = @'
[ブロック] この AWS のコマンドは、AI が実行してよいもの（秘密の値を返さない読み取り）の一覧にありません。

作る・変える・消す操作は、課金が始まる・取り消せないといった結果を伴うため、ユーザーが実行します。
打つべきコマンドをユーザーに伝えて、そこで止まってください。
必要な読み取りが止まったときは、guard-aws.ps1 の $awsAllowed に足してよいかをユーザーに聞いてください。
'@

function Assert-Aws([string[]]$words) {
    $words = @($words | Where-Object { $_ -ne '--%' })

    # AWS のコマンドは --p や --prof のような略し方も受け付ける。略したプロファイルの指定は、中身によらず止める
    if (@($words -match '^--p(r(o(f(i(l)?)?)?)?)?(=|$)').Count) {
        Deny "[ブロック] プロファイルは引数で指定せず、CLAUDE.md の「決まった書き方」の `$env:AWS_PROFILE='$readonlyProfile' を使ってください。"
    }

    $rest = @()
    for ($i = 0; $i -lt $words.Count; $i++) {
        if ($words[$i] -like '--*') {
            if ($words[$i] -notmatch $awsFlags) { $i++ }
        } elseif ($words[$i] -and $words[$i] -notlike '-*') {
            $rest += $words[$i]
        }
    }
    if ($rest.Count -eq 0 -or (Test-Prose $rest[0])) { return }
    $service = $rest[0]
    $op = if ($rest.Count -gt 1) { $rest[1] } else { '' }
    if ($service -eq 'help' -or $op -eq 'help' -or (Test-Prose $op)) { return }

    $pattern = $awsAllowed[$service]
    if (-not $pattern -or $op -notmatch "^(?:$pattern|wait)$") { Deny $reasonAws }

    # パラメータの値の復号。--with-d のような略し方、JSON での指定、変数での指定も止める
    if ($service -eq 'ssm' -and $op -like 'get-parameter*' -and
        (@($words -match '^--(w|cli-i)').Count -or @($rest -match '^[$@(%]').Count)) {
        Deny @'
[ブロック] 秘密の値を表示する操作は、AI には実行させません。

パスワードや鍵の値を AI が表示すると、会話のログに残ります。
あるかどうかを確かめるだけなら、CLAUDE.md の「決まった書き方」の aws ssm describe-parameters を使ってください。
'@
    }
}

# --- 文字として調べる -------------------------------------------------------
# $name（terraform など）が出てくるたびに、その後ろの言葉の並びを返す。; | & や改行、かっこで区切る。
# 引用符は取り除く（"apply" や ap""ply も apply として調べるため）。
function Get-CommandWords([string]$name, [string]$text) {
    # 後ろの :1.16 のような形は、Docker のイメージの版
    $start = '(?<![\w.-])' + $name + '(?:\.exe)?(?::[\w.-]+)?(?=["'']?(?:[\s,]|$))["'']?'
    $word = '\G[^\S\r\n]*,?[^\S\r\n]*((?:"[^"\r\n]*"|''[^''\r\n]*''|[^\s;|&<>(){},])+)'
    foreach ($m in [regex]::Matches($text, $start, 'IgnoreCase')) {
        $words = @()
        $pos = $m.Index + $m.Length
        while ($true) {
            $w = ([regex]$word).Match($text, $pos)
            if (-not $w.Success) { break }
            $pos = $w.Index + $w.Length
            $value = $w.Groups[1].Value
            if ($value -match '^(["'']).*\s.*\1$') {
                # 全体が引用符で囲まれた言葉は、中も分ける（"-chdir=infra apply" など）
                $words += @(($value -replace '["'']', '') -split '\s+' | Where-Object { $_ })
            } else {
                $value = $value -replace '["'']', ''
                if ($value) { $words += $value }
            }
        }
        , $words
    }
}

function Assert-Text([string]$text) {
    foreach ($words in @(Get-CommandWords 'terraform' $text)) { Assert-Terraform $words }
    foreach ($words in @(Get-CommandWords 'aws(?:-cli)?' $text)) { Assert-Aws $words }
}

# --- 構文として調べる -------------------------------------------------------
# 引数を「文章」としてだけ使い、実行しないコマンド。引数に terraform や aws が入っていても調べない
$textTools = '^(rg|grep|findstr|git|gh|echo|cat|type|gc|sls|ls|dir|gci|cp|copy|cd|pwd|diff|fc|where|which|' +
    '(Get|Select|Write|Out|Where|ForEach|Format|Sort|Measure|Test|ConvertTo|ConvertFrom|Join|Split|Copy|Compare|Group|Resolve)-\w+|' +
    'Set-Content|Add-Content|New-Item|Set-Location)$'
# 渡された文字をコマンドとして実行するもの。あれば、文字全体を調べる
$launchers = '^(pwsh|powershell|cmd|bash|sh|zsh|wsl|ssh|python[\d.]*|py|node|npx|docker|env|xargs|sudo|' +
    'iex|icm|sajb|Invoke-\w+|Start-Job|Start-ThreadJob|Register-\w+)$'

function Get-LeafName([string]$name) { ($name -split '[\\/]')[-1] -replace '\.(exe|cmd|bat)$', '' }

# 引数を、引用符を外した言葉にする。かっこや配列は、中の言葉に分ける
function Get-AstWords($elements) {
    $verbatim = $false
    foreach ($e in $elements) {
        if ($verbatim) {
            # --% の後ろは、行の終わりまでが1つの文字としてそのまま渡されるので、ここで言葉に分ける
            $e.Extent.Text -replace '["'']', '' -split '\s+' | Where-Object { $_ }
        } elseif ($e.Extent.Text -eq '--%') {
            $verbatim = $true
        } elseif ($e -is [Management.Automation.Language.StringConstantExpressionAst] -or
            $e -is [Management.Automation.Language.ExpandableStringExpressionAst]) {
            $e.Value
        } elseif ($e -is [Management.Automation.Language.CommandParameterAst] -or
                  $e -is [Management.Automation.Language.VariableExpressionAst]) {
            $e.Extent.Text
        } elseif ($e -isnot [Management.Automation.Language.ScriptBlockExpressionAst]) {
            $e.Extent.Text -split '[\s,"''()@{}]+' | Where-Object { $_ }
        }
    }
}

$parseErrors = $null
$tokens = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($command, [ref]$tokens, [ref]$parseErrors)
$calls = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true))
$names = @($calls | ForEach-Object { Get-LeafName ([string]$_.GetCommandName()) })
# [Diagnostics.Process]::Start("terraform", "apply") のような、.NET の機能での起動
$methodStart = $ast.FindAll({
    $args[0] -is [Management.Automation.Language.InvokeMemberExpressionAst] -and
    $args[0].Extent.Text -match '\b(Start|Invoke\w*|Create|AddScript|AddCommand)\b' }, $true)

if ($toolName -eq 'Bash' -or $parseErrors.Count -or @($names -match $launchers).Count -or @($methodStart).Count) {
    Assert-Text $plain
}

if (-not $parseErrors.Count) {
    for ($n = 0; $n -lt $calls.Count; $n++) {
        $name = $names[$n]
        $elements = @($calls[$n].CommandElements | Select-Object -Skip 1)
        $words = @(Get-AstWords $elements | ForEach-Object { [string]$_ })

        if ($name -eq 'terraform') {
            Assert-Terraform $words
        } elseif ($name -eq 'aws') {
            Assert-Aws $words
        } elseif (-not $name) {
            # & $x のように、名前が変数のもの。terraform や aws を入れて呼ぶ形を止める
            $first = @($words | Where-Object { $_ -notlike '-*' })[0]
            if ($plain -match '(?<![\w.-])terraform(?![\w-])' -and
                $first -match '^(apply|destroy|import|taint|untaint|state|force-unlock|refresh|test|console|query|stacks|workspace|[$@].*)$') {
                Assert-Terraform $words
            }
            if ($plain -match '(?<![\w./-])aws(?![\w./-])' -and $first -and $awsAllowed.ContainsKey($first)) { Assert-Aws $words }
        } elseif ($name -in 'Start-Process', 'start', 'saps') {
            # 引数の順番や渡し方がいろいろあるので、中身によらず止める
            if (@($words -match '(^|[\\/\s])(terraform|aws)(\.exe)?($|\s)').Count) {
                Deny '[ブロック] terraform と aws は、Start-Process を通さずに直接呼んでください（何をするかを調べられないため）。'
            }
        } elseif ($name -notmatch $textTools -and $name -notmatch $launchers) {
            # 知らないコマンド。引数の中に terraform apply などがあれば、実行するかもしれないので調べる
            Assert-Text ($words -join ' ')
        }
    }
}

# --- 読み取り専用以外のプロファイル -----------------------------------------
# --profile の値と、AWS_PROFILE / AWS_DEFAULT_PROFILE に入れる値は、読み取り専用のものを直接書いた形だけを通す。
# 変数で渡す形は、中身が分からないので止める。値を見るだけ（後ろに何も続かない、比べる）は通す。
$profileFlag = '(?<![\w-])--profile(?![\w-])(?!["'']?[\s=,]+["'']?' + $ro + ')'
$envName = 'AWS_(?:DEFAULT_)?PROFILE(?![\w])'
$profileEnv = $envName + '(?!["''})]*[^\S\r\n]*(?:[;|&)\r\n]|$|[^\x00-\x7F]|-(?:eq|ne|like|notlike|match|notmatch|in|notin)\b))' +
    '(?!["''})]*(?:[\s,=]|-Value\b:?)+["'']?' + $ro + ')'
# 値を先に書く形（Set-Item -Value xxx -Path Env:AWS_PROFILE）
$profileEnvValueFirst = '-Value[\s:]+["'']?(?!' + $ro + ')[^;|\r\n]*' + $envName

if ($plain -match $profileFlag -or $plain -match $profileEnv -or $plain -match $profileEnvValueFirst) {
    Deny @"
[ブロック] AI が使ってよい AWS のプロファイルは $readonlyProfile だけです。

書き込みのできるプロファイルを AI が使うと、AWS 側の読み取り専用ロールという
最後の歯止めが効かなくなります。

CLAUDE.md の「決まった書き方」のとおり、`$env:AWS_PROFILE='$readonlyProfile' と名前を直接書いて実行し直してください。
書き込みが必要な作業なら、打つべきコマンドをユーザーに伝えて、そこで止まってください。
"@
}

# --- 認証情報を環境変数で直接渡すこと、別の設定ファイルに切り替えること -----
if ($plain -match '(?<![\w])AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN|SHARED_CREDENTIALS_FILE|CONFIG_FILE)(?![\w])') {
    Deny @'
[ブロック] AWS の認証情報を環境変数で扱う操作は、AI には実行させません。

キーの値を AI が扱うと、会話のログに残るおそれがあります。
AWS へのアクセスは、CLAUDE.md の「決まった書き方」の $env:AWS_PROFILE='booktracker-readonly' を使ってください。
'@
}

# --- 秘密情報の入ったファイル -------------------------------------------------
$reasonAwsDir = @'
[ブロック] AWS の認証情報のフォルダ（~/.aws）を扱う操作は、AI には実行させません。

~/.aws/credentials にはシークレットアクセスキーが平文で入っています。
AI はコマンド経由でプロファイルを使うだけで、キーの中身を知る必要はありません。
使うプロファイルは CLAUDE.md の「決まった書き方」にあります。ほかのことを知りたいときは、ユーザーに聞いてください。
'@
$reasonState = @'
[ブロック] 秘密情報の入ったファイル（Terraform の state と tfvars、手元の .env や鍵のファイル）を読みうる操作は、AI には実行させません。

state と tfvars には自宅の IP などが、.env や鍵のファイルには手元のパスワードや鍵が、平文で入っています。
（DB のパスワードと Rails の秘密の鍵は state に残さない作りですが、実物ではまだ確かめていません。）
何が作られているかは terraform state list で、.env に書く項目は .env.example で見られます。
フォルダの中を検索したいときは、Grep ツールか git grep（.gitignore に書いたファイルを読まない）を使ってください。
ほかの形が要るときは、ユーザーに聞いてください（CLAUDE.md の「決まった書き方」）。
'@
$reasonFindstr = @'
[ブロック] findstr の /f: は、AI には実行させません。

/f: は、調べるファイルの名前を一覧から読むので、Terraform の state などが入っていないかを調べられません。
調べるファイルを直接書くか、Grep ツールか git grep を使ってください。
'@
$stateFiles = 'terraform.tfstate', 'terraform.tfstate.backup', 'terraform.tfvars'

# ワイルドカードを使った名前が、$targets のどれかに当たるか
function Test-Wildcard([string]$pattern, [string[]]$targets) {
    # jq の .[] や .items[]?.name の空の [] は、ワイルドカードとして数えない（gh の --jq を止めないため）。
    # 後ろに [ を挟まない ] があるもの（bash で []] や [].] と書く形）は、ワイルドカードとして数える
    $pattern = $pattern -replace '\[\]\??(?=$|\.|\[)(?![^\[]*\])', ''
    if ($pattern -notmatch '[*?\[]') { return $false }
    foreach ($t in $targets) { try { if ($t -like $pattern) { return $true } } catch { return $true } }
    return $false
}

# 名前をそのまま書く形。~/.aws の中は、ファイルの名前によらず止める
if ($plain -match '(?<![\w])\.aws(?![\w-])') { Deny $reasonAwsDir }
if ($plain -match '[.,{]tfstate(?![\w])' -or $plain -match '[.,{]tfvars(?!\.example)(?![\w])') { Deny $reasonState }

# ワイルドカードで書く形（~/.a?s、infra/terraform.tfst*、infra/* など）
$homeRoot = '^(~|\$HOME|\$\{HOME\}|\$env:USERPROFILE|\$\{env:USERPROFILE\}|[a-z]:[\\/]Users[\\/][^\\/]+|/[a-z]/Users/[^/]+)$'
foreach ($path in ($plain -split '[\s"''`;|&(),=]+')) {
    if ($path -notmatch '[*?\[]') { continue }
    $parts = @($path -split '[\\/]+')
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $parent = $parts[0..([Math]::Max($i - 1, 0))] -join '/'
        $inHome = $i -gt 0 -and $parent -match $homeRoot
        if ((Test-Wildcard $parts[$i] '.aws') -and
            ($inHome -or ($parts[$i].StartsWith('.') -and $parts[$i] -match '[a-z]'))) { Deny $reasonAwsDir }
        # *.tf* のように state を狙える名前か、infra の直下の * のような広い名前
        $inInfra = $i -gt 0 -and $parent -match '(^|/)infra(/(persistent|\*+))?$'
        if ((Test-Wildcard $parts[$i] $stateFiles) -and ($inInfra -or $parts[$i] -match 'tf|terraf')) { Deny $reasonState }
    }
}

# --- 秘密情報の入ったファイルを、フォルダごとまとめて読む形 --------------------
# パスを今のフォルダからの完全なパスに直し、秘密情報の入ったファイルに届くかどうかで調べる。
# - 場所を入れた変数（$d = 'infra' など）は、入れうる値をすべて集めて調べる（$values）。1つでも届けば届くとみなす
# - 一覧を入れた変数（$f = Get-ChildItem infra など）は、その変数をたどって調べる（$tainted）
$repoRoot = Split-Path (Split-Path $PSScriptRoot)
$homeDir = [Environment]::GetFolderPath('UserProfile')
$secretFiles = @(
    foreach ($dir in 'infra', 'infra/persistent') { foreach ($file in $stateFiles) { "$repoRoot/$dir/$file" } }
    "$homeDir/.aws/credentials"
    "$homeDir/.aws/config"
) -replace '\\', '/'

# 手元の秘密の値が入るファイル。無いファイルは読めないので、今あるものだけを数える。
# .env.example（見本）と frontend/.env.development（Git で公開している設定）は含めない
$localSecrets = @(
    foreach ($dir in $repoRoot, "$repoRoot/backend", "$repoRoot/frontend") {
        (Get-ChildItem -LiteralPath $dir -Filter '.env*' -File -Force -ErrorAction SilentlyContinue).FullName
    }
    foreach ($dir in "$repoRoot/backend/config/credentials", "$repoRoot/frontend/playwright/.auth") {
        (Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction SilentlyContinue).FullName
    }
    foreach ($file in "$repoRoot/backend/config/master.key", "$repoRoot/backend/tmp/local_secret.txt") {
        if (Test-Path -LiteralPath $file) { $file }
    }
) -replace '\\', '/'
$localSecrets = @($localSecrets | Where-Object { $_ -and $_ -notmatch '/\.env\.example$|/frontend/\.env\.development$' })
$secretFiles = @($secretFiles) + $localSecrets
# 名前で絞り込む検索（rg -g、git grep --no-index）で、狙われうる名前
$secretNames = @($stateFiles) + @($localSecrets | ForEach-Object { ($_ -split '/')[-1] })

$homeVariable = '^(~|\$HOME|\$\{HOME\}|\$env:USERPROFILE|\$\{env:USERPROFILE\}|\$env:HOME)(?=$|[\\/])'
$repoVariable = '^(\$env:CLAUDE_PROJECT_DIR|\$\{?CLAUDE_PROJECT_DIR\}?)(?=$|[\\/])'
$bashNames = '^(bash|sh|zsh|wsl)$'

# パスの先頭の変数を、入れうる値に置き換える。値が複数あれば、その数だけ返す
function Expand-Path([string]$path, [int]$level = 0) {
    if ($level -lt 5 -and $script:expanded -lt 2000 -and $path -match '^\$\{?([\w:]+)\}?(?=$|[\\/])' -and $script:values.ContainsKey($Matches[1])) {
        $rest = $path.Substring($Matches[0].Length)
        foreach ($value in @($script:values[$Matches[1]])) { $script:expanded++; Expand-Path "$value$rest" ($level + 1) }
    } else {
        $path
    }
}

# パスを、完全なパスの部分（C: / Users / …）に分ける。中身の分からない変数で始まるものは、空を返す
function Resolve-PathParts([string]$path, [string]$base) {
    if ($path -match $homeVariable) { $path = $homeDir + $path.Substring($Matches[0].Length) }
    elseif ($path -match $repoVariable) { $path = $repoRoot + $path.Substring($Matches[0].Length) }
    elseif ($path -match '^\$\{?PWD\}?(?=$|[\\/])') { $path = $base + $path.Substring($Matches[0].Length) }
    if ($path -match '\$') {
        # $repo/infra のように、後ろが infra なら、このリポジトリの infra とみなす
        if ($path -notmatch '[\\/](infra(?:[\\/].*)?)$') { return }
        $path = "$repoRoot/$($Matches[1])"
    }
    $path = $path -replace '^/(?:mnt/)?([a-zA-Z])(?=/|$)', '$1:'
    if ($path -notmatch '^([a-zA-Z]:|[\\/])') { $path = "$base/$path" }

    $parts = [Collections.Generic.List[string]]::new()
    foreach ($part in ($path -split '[\\/]+')) {
        if ($part -eq '..') { if ($parts.Count -gt 1) { $parts.RemoveAt($parts.Count - 1) } }
        elseif ($part -and $part -ne '.') { $parts.Add($part) }
    }
    $parts
}

# $path から下に $depth 段までたどると、秘密情報の入ったファイルに届くか（0 は、そのファイル自身を指すときだけ）
# $filters は -Filter などの名前の絞り込み。当たらない名前のファイルには届かないとみなす
function Test-Reach([string]$path, [string]$base, [int]$depth, [string[]]$filters = @()) {
    $script:expanded = 0
    foreach ($candidate in @(Expand-Path $path)) {
        $parts = @(Resolve-PathParts $candidate $base)
        if (-not $parts.Count) { continue }
        foreach ($file in $secretFiles) {
            $target = @($file -split '/')
            $below = $target.Count - $parts.Count
            if ($below -lt 0 -or $below -gt $depth) { continue }
            if ($filters.Count -and -not @($filters | Where-Object { $_ -eq $target[-1] -or (Test-Wildcard $_ @($target[-1])) }).Count) { continue }
            $hit = $true
            for ($i = 0; $i -lt $parts.Count -and $hit; $i++) {
                $hit = $target[$i] -eq $parts[$i] -or (Test-Wildcard $parts[$i] @($target[$i]))
            }
            if ($hit) { return $true }
        }
    }
    return $false
}
function Test-AnyReach([string[]]$paths, [string]$base, [int]$depth, [string[]]$filters = @()) {
    if (-not $paths.Count) { $paths = @('.') }
    foreach ($p in $paths) { if (Test-Reach $p $base $depth $filters) { return $true } }
    return $false
}

# cd の行き先。候補が複数あれば、秘密情報のあるフォルダを優先する。分からなければ空を返す
function Resolve-Folder([string[]]$paths, [string]$base) {
    $script:expanded = 0
    $folders = @(foreach ($p in $paths) { foreach ($c in @(Expand-Path $p)) { $f = @(Resolve-PathParts $c $base) -join '/'; if ($f) { $f } } })
    $near = @($folders | Where-Object { Test-Reach $_ $base 1 })
    if ($near.Count) { $near[0] } elseif ($folders.Count) { $folders[0] }
}

# 式が表しうるパス。文字、変数、配列、if、Join-Path などを読む。分からないものは何も返さない
function Get-PathValues($node) {
    $lang = 'Management.Automation.Language.'
    if ($node -is ($lang + 'StringConstantExpressionAst') -or $node -is ($lang + 'ExpandableStringExpressionAst')) { $node.Value }
    elseif ($node -is ($lang + 'VariableExpressionAst')) { '$' + $node.VariablePath.UserPath }
    elseif ($node -is ($lang + 'InvokeMemberExpressionAst')) { return }
    elseif ($node -is ($lang + 'MemberExpressionAst')) { Get-PathValues $node.Expression }
    elseif ($node -is ($lang + 'IndexExpressionAst')) { Get-PathValues $node.Target }
    elseif ($node -is ($lang + 'ConvertExpressionAst')) { Get-PathValues $node.Child }
    elseif ($node -is ($lang + 'ParenExpressionAst')) { Get-PathValues $node.Pipeline }
    elseif ($node -is ($lang + 'ArrayLiteralAst')) { foreach ($e in $node.Elements) { Get-PathValues $e } }
    elseif ($node -is ($lang + 'SubExpressionAst') -or $node -is ($lang + 'ArrayExpressionAst')) { Get-PathValues $node.SubExpression }
    elseif ($node -is ($lang + 'StatementBlockAst')) { foreach ($s in $node.Statements) { Get-PathValues $s } }
    elseif ($node -is ($lang + 'IfStatementAst')) {
        foreach ($clause in $node.Clauses) { Get-PathValues $clause.Item2 }
        if ($node.ElseClause) { Get-PathValues $node.ElseClause }
    }
    elseif ($node -is ($lang + 'CommandExpressionAst')) { Get-PathValues $node.Expression }
    elseif ($node -is ($lang + 'PipelineAst')) { if ($node.PipelineElements.Count -eq 1) { Get-PathValues $node.PipelineElements[0] } }
    elseif ($node -is ($lang + 'CommandAst')) {
        $name = Get-LeafName ([string]$node.GetCommandName())
        $arguments = @($node.CommandElements | Select-Object -Skip 1 | ForEach-Object {
            if ($_ -isnot ($lang + 'CommandParameterAst')) { $_ } elseif ($_.Argument) { $_.Argument }
        })
        if ($name -eq 'Join-Path') {
            $joined = @('')
            foreach ($a in $arguments) {
                $next = @(Get-PathValues $a)
                $joined = @(foreach ($j in $joined) { foreach ($n in $next) { if ($j) { "$j/$n" } else { $n } } }) | Select-Object -First 100
            }
            $joined
        } elseif ($name -in 'Resolve-Path', 'rvpa', 'Convert-Path', 'cvpa', 'Get-Item', 'gi') {
            foreach ($a in $arguments) { Get-PathValues $a }
        } elseif ($name -in 'Get-Location', 'gl', 'pwd') {
            '$PWD'
        } elseif ($name -eq 'git' -and $node.Extent.Text -match '--show-toplevel') {
            $repoRoot
        }
    }
}

$valueParams = '^-(Pattern|Filter|Include|Exclude|Depth|Encoding|Context|Property|First|Last|TotalCount|Tail|ErrorAction|ea)$'
# コマンドの引数を、対象のパスと絞り込みに分ける。$skip の引数（検索の語）は、どちらにも数えない
function Get-Target($call, $skip = $null) {
    $paths = @(); $filters = @(); $previous = ''
    foreach ($e in @($call.CommandElements | Select-Object -Skip 1)) {
        if ($null -ne $skip -and [object]::ReferenceEquals($e, $skip)) { $previous = ''; continue }
        $value = $e
        if ($e -is [Management.Automation.Language.CommandParameterAst]) {
            $previous = "-$($e.ParameterName)"
            if (-not $e.Argument) { continue }
            $value = $e.Argument
        }
        $found = @(Get-PathValues $value)
        if (-not $found.Count) { $found = @(Get-AstWords @($value)) }
        if ($previous -match '^-(Filter|Include)$') { $filters += $found }
        elseif ($previous -notmatch $valueParams) { $paths += $found }
        $previous = ''
    }
    @{ Paths = $paths; Filters = $filters }
}

# 検索のコマンドの、検索の語にあたる引数。Select-String .env や git ls-files | sls .env を、.env を読む形と取り違えないため。
# -Pattern や -e があるとき、知らないオプションがあって見分けられないときは、何も返さない（どの引数もファイルとみなす）
function Get-SearchPattern($call, [string]$name) {
    $elements = @($call.CommandElements | Select-Object -Skip 1)
    if ($name -in 'Select-String', 'sls') {
        if (@($elements | Where-Object { $_ -is [Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -like 'patt*' }).Count) { return }
        for ($i = 0; $i -lt $elements.Count; $i++) {
            $e = $elements[$i]
            if ($e -isnot [Management.Automation.Language.CommandParameterAst]) { return $e }
            if ($e.ParameterName -match '^(SimpleMatch|CaseSensitive|Quiet|List|NotMatch|AllMatches|Raw|NoEmphasis)$') { continue }
            if ($e.ParameterName -notmatch '^(Path|LiteralPath|Encoding|Context|Culture|Include|Exclude)$') { return }
            if (-not $e.Argument) { $i++ }
        }
    } elseif ($name -in 'grep', 'egrep', 'fgrep', 'rg') {
        # -e や -f は後ろに書いてもよいので、先に全部の引数を調べる
        if (@($elements | Where-Object { $_.Extent.Text -cmatch '^-[a-zA-Z]*[ef]' -or $_.Extent.Text -match '^--(regexp|file)' }).Count) { return }
        for ($i = 0; $i -lt $elements.Count; $i++) {
            $text = $elements[$i].Extent.Text
            if ($text -eq '--') { return $elements[$i + 1] }
            if ($text -cmatch '^-[niRrlcvoHhwxEFPqsIuSU]+$' -or $text -match '^--(color|include|exclude|exclude-dir)=' -or
                $text -match '^--(recursive|ignore-case|line-number|files-with-matches)$') { continue }
            if ($text -like '-*') { return }
            return $elements[$i]
        }
    } elseif ($name -eq 'findstr') {
        $texts = @($elements | ForEach-Object { $_.Extent.Text -replace '["'']', '' -replace '^//', '/' })
        # /c: は検索の語を、/g: は検索の語のファイルを指定するので、残りはすべてファイル
        if (@($texts -match '^[/-][a-z/-]*[cg]:').Count) { return }
        for ($i = 0; $i -lt $elements.Count; $i++) { if ($texts[$i] -notmatch '^[/-]') { return $elements[$i] } }
    }
}

# 検索のコマンドの対象。検索の語やオプションの値と区別するため、実在するパスだけを数える（無ければ、今のフォルダの全体が対象）
function Select-ExistingPath([string[]]$paths, [string]$base) {
    foreach ($p in $paths) {
        if (-not $p -or $p -like '-*') { continue }
        $script:expanded = 0
        foreach ($c in @(Expand-Path $p)) {
            $full = @(Resolve-PathParts $c $base) -join '/'
            if ($full -and (Test-Path -LiteralPath $full -ErrorAction SilentlyContinue)) { $c }
        }
    }
}

# find の対象、名前の絞り込み、たどる深さ。「! -name」のような否定は、絞り込みに数えない
function Get-FindScope([string[]]$words) {
    $paths = @(foreach ($w in $words) { if ($w -match '^[-!(]') { break }; $w })
    $filters = @(); $depth = 99
    for ($i = 0; $i -lt $words.Count - 1; $i++) {
        if ($words[$i] -match '^-i?name$' -and ($i -eq 0 -or $words[$i - 1] -notin '!', '-not')) { $filters += $words[$i + 1] }
        if ($words[$i] -eq '-maxdepth' -and $words[$i + 1] -match '^\d{1,2}$') { $depth = [int]$words[$i + 1] }
    }
    @{ Paths = $paths; Filters = $filters; Depth = $depth }
}

$readers = '^(Select-String|sls|findstr|[ef]?grep|Get-Content|gc|cat|type|more|less|head|tail|Format-Hex|fhx|strings|xxd|base64|awk|sed)$'
$readMethods = '^(ReadAllText|ReadAllLines|ReadAllBytes|ReadLines|OpenText|OpenRead)$'
# 引数にファイルを直接書いたときだけ調べるもの。$readers に足すと、一覧を | で受け取る sort なども止まるので分ける
$argReaders = '^(rg|diff|fc|cut|nl|tac|od|sort|source|jq|Import-Csv|ipcsv)$'

# ファイルの中身を読むもの（コマンドか、.NET の ReadAllText など）か。
# find -exec cat、xargs cat、iex "cat ..." のように、引数の中で読むコマンドを使うものも数える
function Test-Reader($node) {
    if ($node -is [Management.Automation.Language.InvokeMemberExpressionAst]) { return $node.Member.Extent.Text -match $readMethods }
    if ($node -isnot [Management.Automation.Language.CommandAst]) { return $false }
    $name = Get-LeafName ([string]$node.GetCommandName())
    if ($name -match $readers) { return $true }
    if ($name -match $textTools -or $name -match '^(%|\?|foreach|where|select|sort|measure|group)$') { return $false }
    $words = @(Get-AstWords @($node.CommandElements | Select-Object -Skip 1) | ForEach-Object { "$_" -split '[\s"''();|&]+' })
    return [bool]@($words | Where-Object { $_ -match $readers -or ($name -eq 'xargs' -and $_ -match $bashNames) }).Count
}
function Test-ContainsReader($node) { $null -ne $node.Find({ Test-Reader $args[0] }, $true) }

# 一覧を、ファイルではなく名前の文字にして渡すか。Select-String は、文字を渡されると中身を読まずに、その文字を調べる
$textMembers = '^(Name|FullName|BaseName|Extension|DirectoryName|Length|Count|LastWriteTime)$'
function Test-TextOutput($element) {
    if ($element -is [Management.Automation.Language.CommandExpressionAst]) {
        return $element.Expression -is [Management.Automation.Language.MemberExpressionAst] -and
            $element.Expression -isnot [Management.Automation.Language.InvokeMemberExpressionAst] -and
            $element.Expression.Member.Extent.Text -match $textMembers
    }
    if ($element -isnot [Management.Automation.Language.CommandAst]) { return $false }
    $name = Get-LeafName ([string]$element.GetCommandName())
    $texts = @($element.CommandElements | Select-Object -Skip 1 | ForEach-Object { $_.Extent.Text })
    if ($name -in 'Get-ChildItem', 'gci', 'ls', 'dir') { return $texts -contains '-Name' }
    if ($name -in 'ForEach-Object', '%', 'foreach') { return $texts.Count -eq 1 -and $texts[0] -match $textMembers }
    if ($name -in 'Select-Object', 'select') { return $texts.Count -eq 2 -and $texts[0] -match '^-exp' -and $texts[1] -match $textMembers }
    return $name -eq 'Out-String'
}

# 名前の文字を | で受け取ったとき、文字のまま次に渡すか。
# Get-Item や Resolve-Path のように、文字をファイルに戻す書き方はいろいろあって並べきれない。
# そのため、文字のまま渡すと分かっているものだけを通し、ほかは、ファイルに戻ったとみなす
function Test-KeepsText($element) {
    if ($element -isnot [Management.Automation.Language.CommandAst]) { return $false }
    $name = Get-LeafName ([string]$element.GetCommandName())
    if ($name -match '^(findstr|[ef]?grep|rg|head|tail|awk|sed|cut|tr|uniq|Select-String|sls|Where-Object|where|\?|Sort-Object|sort|Get-Unique|gu|Out-String)$') { return $true }
    if ($name -notmatch '^(ForEach-Object|foreach|%|Select-Object|select)$') { return $false }
    # 中でコマンドを呼ぶ、型を変える、Path などの項目を作るものは、ファイルに戻しうる
    foreach ($e in @($element.CommandElements | Select-Object -Skip 1)) {
        if ($null -ne $e.Find({
            $args[0] -is [Management.Automation.Language.CommandAst] -or
            $args[0] -is [Management.Automation.Language.HashtableAst] -or
            $args[0] -is [Management.Automation.Language.ConvertExpressionAst] -or
            $args[0] -is [Management.Automation.Language.TypeExpressionAst] }, $true)) { return $false }
    }
    return $true
}

# 秘密情報の入ったファイルの一覧を | で受け取ったとき、その中身を読むか
function Test-ReadsPiped($element, [bool]$isText, [bool]$isBash) {
    $name = if ($element -is [Management.Automation.Language.CommandAst]) { Get-LeafName ([string]$element.GetCommandName()) }
    if (-not $name -or $name -notmatch $readers) { return Test-ContainsReader $element }
    if ($isBash) { return $false }
    if ($name -in 'Get-Content', 'gc', 'cat', 'type') { return $true }
    # head や findstr などは、名前の一覧を文字として受け取るだけで、ファイルは読まない
    return -not $isText -and $name -in 'Select-String', 'sls', 'Format-Hex', 'fhx'
}

# 秘密情報の入ったファイルを含む一覧を作るコマンドか
function Test-Lister($call, [string]$base) {
    $name = Get-LeafName ([string]$call.GetCommandName())
    if ($name -in 'Get-ChildItem', 'gci', 'ls', 'dir', 'Get-Item', 'gi', 'Resolve-Path', 'rvpa') {
        $target = Get-Target $call
        $recurse = @($call.CommandElements | Where-Object { $_.Extent.Text -match '^-(r|re|rec\w*|s|dep\w*)(:.*)?$' }).Count
        $depth = if ($name -in 'Get-Item', 'gi', 'Resolve-Path', 'rvpa') { 0 } elseif ($recurse) { 99 } else { 1 }
        return Test-AnyReach $target.Paths $base $depth $target.Filters
    }
    if ($name -eq 'find') {
        $scope = Get-FindScope @(Get-AstWords @($call.CommandElements | Select-Object -Skip 1))
        return Test-AnyReach $scope.Paths $base $scope.Depth $scope.Filters
    }
    return $false
}

# その中に、秘密情報の入ったファイルの一覧を作るコマンドか、その一覧を入れた変数があるか
function Test-Tainted($node) {
    $null -ne $node.Find({
        ($args[0] -is [Management.Automation.Language.CommandAst] -and $script:listers.Contains($args[0].Extent.StartOffset)) -or
        ($args[0] -is [Management.Automation.Language.VariableExpressionAst] -and $script:tainted.Contains($args[0].VariablePath.UserPath))
    }, $true)
}
function Add-Tainted($node) {
    foreach ($v in $node.FindAll({ $args[0] -is [Management.Automation.Language.VariableExpressionAst] }, $true)) {
        $null = $script:tainted.Add($v.VariablePath.UserPath)
    }
}

# .gitignore を無視して検索する形（state まで読む）か。対象のパスが秘密情報に届くときだけ止める
function Assert-Search($call, [string]$name, [string]$base) {
    if ($name -notin 'rg', 'grep', 'findstr', 'git') { return }
    $words = @(Get-AstWords @($call.CommandElements | Select-Object -Skip 1))
    $sub = ''
    if ($name -eq 'rg') {
        $ignoreOff = @($words -cmatch '^(--no-ignore(-vcs|-dot)?|--unrestricted|-[a-zA-Z]*u[a-zA-Z]*)$').Count
        # -g で名前を指定すると、.gitignore に書いたファイルでも検索される
        for ($i = 0; $i -lt $words.Count; $i++) {
            $glob = if ($words[$i] -cmatch '^(-g|--i?glob)$') { [string]$words[$i + 1] }
                elseif ($words[$i] -cmatch '^(?:-g=?|--i?glob=)(.+)$') { $Matches[1] } else { '' }
            if (-not $glob -or $glob.StartsWith('!')) { continue }
            $leaf = ($glob -split '/')[-1]
            $folder = if ($glob -match '^([^*?\[]+)/') { $Matches[1] } else { '.' }
            if (($leaf -in $secretNames -or (Test-Wildcard $leaf $secretNames)) -and (Test-Reach $folder $base 99)) { $ignoreOff = 1 }
        }
        if (-not $ignoreOff) { return }
    } elseif ($name -eq 'grep') {
        if (-not @($words -cmatch '^(--recursive|--dereference-recursive|-[a-zA-Z]*[rR][a-zA-Z]*)$').Count) { return }
    } elseif ($name -eq 'findstr') {
        # スイッチは /spin や /s/d:infra のようにつなげて書ける。Bash ツールでは //s と書くこともある
        $words = @($words | ForEach-Object { "$_" -replace '["'']', '' -replace '^//', '/' })
        $switches = @($words -match '^[/-]')
        # /f: は、調べるファイルの名前を、別のファイルか、| で渡された一覧（/f:/）から読む。中身を調べられないので止める
        if (@($switches -match '^[/-][a-z/-]*f:').Count) { Deny $reasonFindstr }
        # /d: は、今のフォルダの代わりに探すフォルダ（; で区切って並べる）。/s が無くても効く
        $folders = @(foreach ($s in $switches) { if ($s -match '^[/-][a-z/-]*d:(.+)$') { $Matches[1] -split ';' | Where-Object { $_ } } })
        $recurse = @($switches -match '^[/-][a-z/-]*s[a-z/-]*(:|$)').Count
        if (-not $recurse -and -not $folders.Count) { return }
        $depth = if ($recurse) { 99 } else { 1 }
        # 場所の分からない /d:（中身の分からない変数や、cmd の %CD%・!D!・inf^ra のような書き方）は、
        # どこでも指せるとみなし、今のフォルダとリポジトリの全体を調べる
        if (@($folders | Where-Object { $_ -match '[%^!]' -or -not (Resolve-Folder @($_) $base) }).Count) {
            $folders += '.', $repoRoot
            $depth = 99
        } elseif (-not $folders.Count) { $folders = @('.') }
        # 対象は「フォルダ\名前」で、/s があれば、その名前を下のフォルダからも探す
        foreach ($w in $words) {
            if ($w -match '^[/-]') { continue }
            $below = if ($w -match '^(.*)[\\/]') { $Matches[1] } else { '.' }
            $leaf = ($w -split '[\\/]')[-1]
            foreach ($folder in $folders) {
                $path = if ($below -match '^([a-z]:|[\\/~$])') { $below } elseif ($below -eq '.') { $folder } else { "$folder/$below" }
                if (Test-Reach $path $base $depth @($leaf)) { Deny $reasonState }
            }
        }
        return
    } else {
        for ($i = 0; $i -lt $words.Count -and -not $sub; $i++) {
            if ($words[$i] -ceq '-C') { $i++; $moved = Resolve-Folder @([string]$words[$i]) $base; if ($moved) { $base = $moved } }
            elseif ($words[$i] -ceq '-c') { $i++ }
            elseif ($words[$i] -notlike '-*') { $sub = $words[$i] }
        }
        $words = @($words | Select-Object -Skip $i)
        if ($sub -notin 'grep', 'diff' -or -not @($words -match '^(--no-ind\w*|--no-exc[\w-]*)$').Count) { return }
        $split = [Array]::IndexOf($words, '--')
        if ($split -ge 0 -and $split -lt $words.Count - 1) {
            # -- の後ろは対象のパス。ワイルドカードは / もまたぐので、最後の名前だけで調べる
            foreach ($p in $words[($split + 1)..($words.Count - 1)]) {
                $leaf = ($p -split '/')[-1]
                if ($leaf -match '[*?\[]' ? (Test-Wildcard $leaf $secretNames) : (Test-Reach $p $base 99)) { Deny $reasonState }
            }
            return
        }
    }

    $searched = @(Select-ExistingPath $words $base)
    if ($sub -eq 'diff' -and -not $searched.Count) { return }
    if (Test-AnyReach $searched $base 99) { Deny $reasonState }
}

# 変数に入れうる値を集める
function Add-Value([string]$name, [string[]]$new) {
    $old = if ($script:values.ContainsKey($name)) { @($script:values[$name]) } else { @() }
    $script:values[$name] = @(@($old) + @($new) | Select-Object -Unique -First 1000)
}
function Initialize-Values($ast, $inherited) {
    $script:values = @{}
    foreach ($key in $inherited.Keys) { $script:values[$key] = $inherited[$key] }
    $nodes = $ast.FindAll({
        $args[0] -is [Management.Automation.Language.AssignmentStatementAst] -or
        $args[0] -is [Management.Automation.Language.ForEachStatementAst] -or
        $args[0] -is [Management.Automation.Language.PipelineAst] }, $true)
    foreach ($node in $nodes) {
        if ($node -is [Management.Automation.Language.AssignmentStatementAst]) {
            $new = @(Get-PathValues $node.Right)
            if (-not $new.Count) { continue }
            foreach ($v in $node.Left.FindAll({ $args[0] -is [Management.Automation.Language.VariableExpressionAst] }, $true)) {
                $name = $v.VariablePath.UserPath
                if ($node.Operator -eq 'PlusEquals' -and $script:values.ContainsKey($name)) {
                    # 文字なら後ろにつながり、配列なら1つ増えるので、両方を入れる
                    Add-Value $name @(foreach ($o in @($script:values[$name])) { foreach ($n in $new) { "$o$n" } })
                }
                Add-Value $name $new
            }
        } elseif ($node -is [Management.Automation.Language.ForEachStatementAst]) {
            $new = @(Get-PathValues $node.Condition)
            if ($new.Count) { Add-Value $node.Variable.VariablePath.UserPath $new }
        } elseif ($node.PipelineElements.Count -gt 1 -and $node.PipelineElements[0] -is [Management.Automation.Language.CommandExpressionAst]) {
            # 'docs','infra' | ForEach-Object { ... $_ ... }
            $new = @(Get-PathValues $node.PipelineElements[0])
            if ($new.Count) { Add-Value '_' $new; Add-Value 'PSItem' $new }
        }
    }
}

function Assert-NoBulkRead($ast, [string]$base, [int]$nest, $inherited, [bool]$isBash) {
    $commands = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true))
    $script:listers = [Collections.Generic.HashSet[int]]::new()
    $script:tainted = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    Initialize-Values $ast $inherited

    # cd を追いながら、コマンドを順に調べる
    $stack = [Collections.Generic.Stack[string]]::new()
    $inner = @()
    foreach ($c in $commands) {
        $name = Get-LeafName ([string]$c.GetCommandName())
        if ($name -in 'Set-Location', 'sl', 'cd', 'chdir', 'Push-Location', 'pushd') {
            if ($name -in 'Push-Location', 'pushd') { $stack.Push($base) }
            $to = @((Get-Target $c).Paths)
            $moved = if ($to.Count) { Resolve-Folder $to $base }
            if ($moved) { $base = $moved }
        } elseif ($name -in 'Pop-Location', 'popd') {
            if ($stack.Count) { $base = $stack.Pop() }
        }
        Assert-Search $c $name $base
        if (Test-Lister $c $base) { $null = $script:listers.Add($c.Extent.StartOffset) }
        # cat infra/* のように、読むコマンドに直接渡す形。
        # findstr の /d: は探すフォルダを変えるので、ここでは今のフォルダとして調べない（上の Assert-Search が調べる）。
        # /d: と数えるのはスイッチの引数だけ（検索の語の中の /d: は数えない）
        $movesFolder = $name -eq 'findstr' -and @(Get-AstWords @($c.CommandElements | Select-Object -Skip 1) |
            Where-Object { ("$_" -replace '["'']', '' -replace '^//', '/') -match '^[/-][a-z/-]*d:.' }).Count
        if (($name -match $readers -or $name -match $argReaders) -and -not $movesFolder) {
            $pattern = Get-SearchPattern $c $name
            # findstr x,* のようなコンマでつないだ形は、外のコマンドには別々の引数で渡りうるので、丸ごとは外さない
            if ($name -notin 'Select-String', 'sls' -and $pattern -is [Management.Automation.Language.ArrayLiteralAst]) { $pattern = $null }
            $paths = @((Get-Target $c $pattern).Paths)
            if ($paths.Count -and (Test-AnyReach $paths $base 0)) { Deny $reasonState }
        }
        # pwsh -c "..." のように、別のシェルに渡す文字は、あとで中を調べる
        if ($name -match '^(pwsh|powershell|bash|sh|zsh|wsl|cmd|iex|Invoke-Expression)$') {
            foreach ($e in $c.CommandElements) {
                if (($e -is [Management.Automation.Language.StringConstantExpressionAst] -or
                     $e -is [Management.Automation.Language.ExpandableStringExpressionAst]) -and $e.Value -match '\s') {
                    $text = $e.Value
                    # cmd では ; はコマンドの区切りではない。findstr の /d:docs;infra が途中で切れないように、引用符で囲む
                    if ($name -eq 'cmd') { $text = $text -replace '(?<=\s)([/-][a-z/-]*d:[^\s"&|]*;[^\s"&|]*)', '"$1"' }
                    $inner += @{ Text = $text; Base = $base; Bash = $name -match $bashNames }
                }
            }
        }
    }

    # [IO.File]::ReadAllText(".env") のように、.NET の機能で直接読む形
    foreach ($m in $ast.FindAll({ $args[0] -is [Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
        if ($m.Member.Extent.Text -notmatch $readMethods) { continue }
        $paths = @(foreach ($a in $m.Arguments) { if ($a) { Get-PathValues $a } })
        if ($paths.Count -and (Test-AnyReach $paths $base 0)) { Deny $reasonState }
    }

    if ($script:listers.Count) {
        # 一覧を入れた変数をたどる（変数から変数へ移すこともあるので、増えなくなるまで繰り返す）
        $assignments = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.AssignmentStatementAst] }, $true))
        $loops = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.ForEachStatementAst] }, $true))
        do {
            $count = $script:tainted.Count
            foreach ($a in $assignments) { if (Test-Tainted $a.Right) { Add-Tainted $a.Left } }
            foreach ($l in $loops) { if (Test-Tainted $l.Condition) { Add-Tainted $l.Variable } }
        } while ($script:tainted.Count -gt $count)

        # 一覧を引数で受け取って読む形（find -exec cat のように、自分で一覧を作って読むものも含む）
        foreach ($node in $ast.FindAll({ Test-Reader $args[0] }, $true)) { if (Test-Tainted $node) { Deny $reasonState } }
        # 一覧を | や .ForEach({ }) で受け取って読む形
        foreach ($pipe in $ast.FindAll({ $args[0] -is [Management.Automation.Language.PipelineAst] }, $true)) {
            $fed = $false; $isText = $false
            foreach ($element in $pipe.PipelineElements) {
                if ($fed -and (Test-ReadsPiped $element $isText $isBash)) { Deny $reasonState }
                if (Test-Tainted $element) { $fed = $true }
                if ($fed) { $isText = (Test-TextOutput $element) -or ($isText -and (Test-KeepsText $element)) }
            }
        }
        foreach ($m in $ast.FindAll({ $args[0] -is [Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
            if ((Test-Tainted $m.Expression) -and @($m.Arguments | Where-Object { $_ -and (Test-ContainsReader $_) }).Count) { Deny $reasonState }
        }
    }

    if ($nest -ge 3) { return }
    $current = $script:values
    foreach ($i in $inner) {
        $parsed = [Management.Automation.Language.Parser]::ParseInput($i.Text, [ref]$null, [ref]$null)
        Assert-NoBulkRead $parsed $i.Base ($nest + 1) $current $i.Bash
    }
}

if (-not $cwd) { $cwd = (Get-Location).Path }
$script:values = @{}
$cwd = @(Resolve-PathParts $cwd $repoRoot) -join '/'
Assert-NoBulkRead $ast $cwd 0 @{} ($toolName -eq 'Bash')

# cat < .env のような bash の入力の切り替えは、PowerShell の構文として読めないので、< の後ろを文字で調べる
if ($parseErrors.Count) {
    foreach ($m in [regex]::Matches($plain, '(?<![<\d])<[^\S\r\n]*["'']?([^\s"''<>|;&()]+)')) {
        if (Test-Reach $m.Groups[1].Value $cwd 0) { Deny $reasonState }
    }
}

# bash の for や while は PowerShell の構文として読めないので、find で一覧を作って読む形を文字で調べる。
# find ... | head のように、名前の一覧を受け取るだけのものは数えない
if ($parseErrors.Count -and $plain -match '(?<!\|\s*)(?<![\w-])(cat|[ef]?grep|head|tail|less|more|awk|sed|strings|xxd|base64)(?![\w-])') {
    foreach ($m in [regex]::Matches($plain, '(?<![\w-])find((?:\s+[^\s;|&()<>]+)*)')) {
        $scope = Get-FindScope @($m.Groups[1].Value -replace '["'']', '' -split '\s+' | Where-Object { $_ })
        if (Test-AnyReach $scope.Paths $cwd $scope.Depth $scope.Filters) { Deny $reasonState }
    }
}

exit 0
