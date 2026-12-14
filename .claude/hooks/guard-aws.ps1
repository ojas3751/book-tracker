# AWS と Terraform について、AI に実行させない操作をブロックする。
# - Terraform：下の $tfAllowed にあるサブコマンド（書き方の確認や plan など）だけを通し、ほかは止める
# - AWS のコマンド：下の $awsAllowed にあるサービスと操作（読み取り）だけを通し、ほかは止める
# - 読み取り専用以外のプロファイルの使用、認証情報の直接指定
# - 秘密情報の入ったファイル（~/.aws の中、Terraform の state と tfvars）を扱うこと
#
# 「危ないものを並べて止める」のではなく「通してよいものを並べて、ほかは止める」形にしている。
# 並べ忘れたときに、通ってしまうのではなく、止まる側に倒れるようにするため。
# 読み取りの操作で、必要なのに止まるものがあれば、秘密の値を返さないことを確かめてから $awsAllowed に足す。
#
# AI が使ってよいのは、読み取り専用のロールに切り替えるプロファイル（下の $readonlyProfile）だけ。
# そのロールも、秘密の値（パラメータストアなど）を読むことはできてしまう。値を表示させない歯止めは、このフックだけ。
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
$toolName = ''
try {
    $payload = $raw | ConvertFrom-Json
    $command = [string]$payload.tool_input.command
    $toolName = [string]$payload.tool_name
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
$awsAllowed = @{
    'sts'            = 'get-caller-identity'
    'configure'      = 'list|list-profiles'
    'ec2'            = '(?!describe-instance-attribute$|describe-launch-template-versions$)describe-[\w-]+'
    'rds'            = 'describe-[\w-]+'
    'iam'            = '(get|list|simulate)-[\w-]+'
    'ssm'            = 'describe-[\w-]+|list-[\w-]+|get-parameters?|get-parameters-by-path|get-parameter-history|get-connection-status'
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

state には DB のパスワードや Rails の秘密の鍵が平文で入っていて、表示すると会話のログに残ります。
一覧が見たいときは terraform state list、中身は terraform show（秘密の値は隠れる）を使ってください。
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
    # AWS のコマンドは --prof のような略し方も受け付ける。略したプロファイルの指定は、中身によらず止める
    if (@($words -match '^--pr(o(f(i(l)?)?)?)?(=|$)').Count) {
        Deny "[ブロック] プロファイルの指定は、略さずに --profile $readonlyProfile と書いてください。"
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
        (@($words -match '^--(w|cli-i)').Count -or @($rest -match '^[$@(]').Count)) {
        Deny @'
[ブロック] 秘密の値を表示する操作は、AI には実行させません。

パスワードや鍵の値を AI が表示すると、会話のログに残ります。
あるかどうかを確かめるだけなら、aws ssm describe-parameters か、--with-decryption を付けない形を使ってください。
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
    foreach ($e in $elements) {
        if ($e -is [Management.Automation.Language.StringConstantExpressionAst] -or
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

--profile $readonlyProfile（または AWS_PROFILE=$readonlyProfile）と、名前を直接書いて実行し直してください。
書き込みが必要な作業なら、打つべきコマンドをユーザーに伝えて、そこで止まってください。
"@
}

# --- 認証情報を環境変数で直接渡すこと、別の設定ファイルに切り替えること -----
if ($plain -match '(?<![\w])AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN|SHARED_CREDENTIALS_FILE|CONFIG_FILE)(?![\w])') {
    Deny @'
[ブロック] AWS の認証情報を環境変数で扱う操作は、AI には実行させません。

キーの値を AI が扱うと、会話のログに残るおそれがあります。
AWS へのアクセスは --profile booktracker-readonly だけで行ってください。
'@
}

# --- 秘密情報の入ったファイル -------------------------------------------------
$reasonAwsDir = @'
[ブロック] AWS の認証情報のフォルダ（~/.aws）を扱う操作は、AI には実行させません。

~/.aws/credentials にはシークレットアクセスキーが平文で入っています。
AI はコマンド経由でプロファイルを使うだけで、キーの中身を知る必要はありません。
プロファイルの名前の一覧は aws configure list-profiles で見られます。
'@
$reasonState = @'
[ブロック] Terraform の state と tfvars のファイルを読みうる操作は、AI には実行させません。

state には DB のパスワードや Rails の秘密の鍵が、tfvars には自宅の IP が、平文で入っています。
何が作られているかは terraform state list で見られます。
infra の中を検索したいときは、rg（.gitignore に書いたファイルを読まない）を、--no-ignore や -u を付けずに使うか、
-Filter *.tf のように対象のファイルを絞ってください。
'@
$stateFiles = 'terraform.tfstate', 'terraform.tfstate.backup', 'terraform.tfvars'

# ワイルドカードを使った名前が、$targets のどれかに当たるか
function Test-Wildcard([string]$pattern, [string[]]$targets) {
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

# フォルダをまとめて読む形。state のある infra か、それを含む場所（リポジトリの全体、ホーム）が対象のとき
$notRoot = '^(?!(\.|\./|\.\\|\*|~|~[\\/]|\$HOME|\$PWD|.*book-tracker[\\/]?)$)'
function Test-CoversState([string[]]$paths) {
    if ($paths.Count -eq 0) { return $true }
    foreach ($p in $paths) {
        if ($p -notmatch $notRoot) { return $true }
        if ($p -match '(^|[\\/])infra([\\/]|$)' -and $p -notmatch 'infra[\\/]+ec2-setup' -and $p -notmatch '\.(tf|md|hcl|example)$') { return $true }
    }
    return $false
}

$valueParams = '^-(Pattern|Filter|Include|Exclude|Depth|Encoding|Context|Property|First|Last|TotalCount|Tail|ErrorAction|ea)$'
foreach ($pipe in @($ast.FindAll({ $args[0] -is [Management.Automation.Language.PipelineAst] }, $true))) {
    $listing = $null
    $reads = $pipe.Extent.Text -match '(?<![\w-])(Select-String|sls|findstr|grep|Get-Content|gc|cat|type|ReadAllText|ReadAllLines|OpenText)(?![\w-])'
    foreach ($c in @($pipe.PipelineElements | Where-Object { $_ -is [Management.Automation.Language.CommandAst] })) {
        $name = Get-LeafName ([string]$c.GetCommandName())
        $elements = @($c.CommandElements | Select-Object -Skip 1)

        # 対象のパスと、絞り込み（-Filter / -Include）を取り出す
        $paths = @(); $filters = @(); $previous = ''
        foreach ($e in $elements) {
            if ($e -is [Management.Automation.Language.CommandParameterAst]) { $previous = $e.Extent.Text; continue }
            $values = @(Get-AstWords @($e))
            if ($previous -match '^-(Filter|Include)$') { $filters += $values }
            elseif ($previous -notmatch $valueParams) { $paths += $values }
            $previous = ''
        }
        $narrowed = $filters.Count -and -not @($filters | Where-Object { $_ -in $stateFiles -or (Test-Wildcard $_ $stateFiles) }).Count
        $flags = @($elements | ForEach-Object { $_.Extent.Text })
        # rg や grep の対象。検索の語やオプションの値と区別するため、実在するパスだけを数える（無ければ全体が対象とみなす）
        $searched = @($paths | Where-Object { $_ -and $_ -notlike '-*' -and (Test-Path -LiteralPath $_ -ErrorAction SilentlyContinue) })

        if ($name -in 'Get-ChildItem', 'gci', 'ls', 'dir') {
            $recurse = @($flags -match '^-(r|re|rec\w*|s|Depth)$').Count
            $directInfra = @($paths -match '(^|[\\/])infra([\\/]persistent)?[\\/]?$').Count
            if ($reads -and -not $narrowed -and ($recurse -or $directInfra) -and (Test-CoversState $paths)) { Deny $reasonState }
        } elseif ($name -eq 'rg') {
            $ignoreOff = @($flags -cmatch '^(--no-ignore(-vcs|-dot)?|--unrestricted|-[a-zA-Z]*u[a-zA-Z]*)$').Count
            if ($ignoreOff -and (Test-CoversState $searched)) { Deny $reasonState }
        } elseif ($name -eq 'grep') {
            if (@($flags -cmatch '^(--recursive|--dereference-recursive|-[a-zA-Z]*[rR][a-zA-Z]*)$').Count -and
                (Test-CoversState $searched)) { Deny $reasonState }
        } elseif ($name -eq 'findstr') {
            if (@($flags -match '^/s$').Count) { Deny $reasonState }
        }
    }
}

exit 0
