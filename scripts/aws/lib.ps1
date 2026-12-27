# =============================================================================
# start.ps1・deploy.ps1・stop.ps1 で共通に使う関数
# =============================================================================
#
# このファイルは単独では実行しない（start.ps1 などが読み込む）。
# 使い方は infra/README.md の「作業の始めと終わり」。

$ErrorActionPreference = 'Stop'

# リポジトリのいちばん上のフォルダと、Terraform のフォルダ
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$InfraDir = Join-Path $RepoRoot 'infra'
$PersistentDir = Join-Path $InfraDir 'persistent'
$RemoteDir = Join-Path $PSScriptRoot 'remote'
$BuildDir = Join-Path $PSScriptRoot 'build'

# apply・destroy、S3 への書き込み、EC2 への命令には、作業者ユーザー（booktracker-worker）の鍵を使う。
# 登録のしかたは infra/README.md。この鍵だけでは書き込めず、MFA の6桁の数字が要る（Start-MfaSession）
$env:AWS_PROFILE = 'booktracker'
# 作業者ユーザーに登録した MFA の機器の名前
$MfaDeviceName = 'booktracker-worker'
# 一時的な鍵が使える秒数（2時間）
$MfaSessionSeconds = 7200

# 一時ファイルの名前の先頭
$TempPrefix = 'booktracker'

function Write-Step([string]$Message) {
    Write-Host ''
    Write-Host "=== $Message ===" -ForegroundColor Cyan
}

function Write-Ok([string]$Message) { Write-Host $Message -ForegroundColor Green }
function Write-Warn([string]$Message) { Write-Host $Message -ForegroundColor Yellow }
function Write-Bad([string]$Message) { Write-Host $Message -ForegroundColor Red }

# AWS CLI を実行し、失敗したら止める。
function Invoke-Aws {
    $out = & aws @args
    if ($LASTEXITCODE -ne 0) { throw "aws $($args -join ' ') が失敗しました" }
    return $out
}

# MFA の6桁の数字を聞き、書き込みのできる一時的な鍵を受け取る。
# 鍵は環境変数にだけ持ち、ファイルには書かない（書くと、同じ PC のほかのプログラムが使えてしまう）。
# 環境変数の鍵は AWS CLI と Terraform の両方で、プロファイルの鍵より先に使われる。
function Start-MfaSession {
    # 前の一時的な鍵が残っていると、作業者の鍵の代わりに使われてしまうので、先に消す
    $env:AWS_ACCESS_KEY_ID = $null
    $env:AWS_SECRET_ACCESS_KEY = $null
    $env:AWS_SESSION_TOKEN = $null

    $account = Invoke-Aws sts get-caller-identity --query Account --output text
    $code = (Read-Host 'MFA の6桁の数字（booktracker-worker）').Trim()
    if ($code -notmatch '^\d{6}$') { throw '6桁の数字を入れてください' }

    $json = Invoke-Aws sts get-session-token --serial-number "arn:aws:iam::${account}:mfa/$MfaDeviceName" `
        --token-code $code --duration-seconds $MfaSessionSeconds --query Credentials --output json
    $c = $json | ConvertFrom-Json
    $env:AWS_ACCESS_KEY_ID = $c.AccessKeyId
    $env:AWS_SECRET_ACCESS_KEY = $c.SecretAccessKey
    $env:AWS_SESSION_TOKEN = $c.SessionToken
}

# $Name の環境変数を外して $Action を実行し、終わったら（失敗しても）元に戻す。
# npm のように、外から取ってきた部品のスクリプトが動く処理に、鍵を引き継がせないために使う
function Invoke-WithoutEnv([string[]]$Name, [scriptblock]$Action) {
    $saved = @{}
    foreach ($n in $Name) {
        $saved[$n] = [Environment]::GetEnvironmentVariable($n)
        # ただの $null を渡すと空の値の変数が残るので、[NullString]::Value で消す
        [Environment]::SetEnvironmentVariable($n, [NullString]::Value)
    }
    try { & $Action }
    finally {
        foreach ($n in $Name) {
            $value = if ($null -eq $saved[$n]) { [NullString]::Value } else { $saved[$n] }
            [Environment]::SetEnvironmentVariable($n, $value)
        }
    }
}

# terraform output を、名前 → 値 の表にして返す。何も作っていなければ空の表。
function Get-TerraformOutputs([string]$Dir) {
    $json = & terraform "-chdir=$Dir" output -json
    if ($LASTEXITCODE -ne 0) { throw "terraform output が失敗しました（$Dir）" }
    $result = @{}
    $parsed = $json | ConvertFrom-Json
    foreach ($p in $parsed.PSObject.Properties) { $result[$p.Name] = $p.Value.value }
    return $result
}

function Get-InfraOutputs { return Get-TerraformOutputs $InfraDir }

# 消さない方（infra/persistent）の名前。infra をまだ apply していなくても読める。
function Get-PersistentOutputs {
    $out = Get-TerraformOutputs $PersistentDir
    if (-not $out.bucket_name) { throw 'S3 バケットの名前を読めません（infra/persistent を apply しましたか？）' }
    return $out
}

# 版の正本（1か所にだけ書いたもの）を読む（要件定義書 7.4）
function Get-AmazonLinuxRelease {
    return (Get-Content -Raw (Join-Path $RepoRoot '.amazon-linux-version')).Trim()
}

# RDS の MySQL の版。infra/variables.tf の db_engine_version の既定値を読む（DB の退避に使う道具の版をそろえる）
function Get-MySqlVersion {
    $text = Get-Content -Raw (Join-Path $InfraDir 'variables.tf')
    $m = [regex]::Match($text, '(?s)variable\s+"db_engine_version"\s*\{.*?default\s*=\s*"([0-9.]+)"')
    if (-not $m.Success) { throw 'infra/variables.tf から db_engine_version を読めません' }
    return $m.Groups[1].Value
}

# ファイルの SHA-256 を base64 で返す（S3 のチェックサムと、EC2 側の sha256_b64 と同じ形）。
function Get-Sha256Base64([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($Path)
    try { return [Convert]::ToBase64String($sha.ComputeHash($stream)) } finally { $stream.Dispose(); $sha.Dispose() }
}

# S3 にファイルを、チェックサム付きで置き、版の ID を返す。
# 途中で壊れていたら S3 が受け取りを拒否する。
function Send-S3Object([string]$Bucket, [string]$Region, [string]$Key, [string]$Path) {
    $sum = Get-Sha256Base64 $Path
    $ver = Invoke-Aws s3api put-object --region $Region --bucket $Bucket --key $Key --body $Path `
        --checksum-algorithm SHA256 --checksum-sha256 $sum --query VersionId --output text
    return [ordered]@{ version_id = $ver; sha256_b64 = $sum; size = (Get-Item $Path).Length }
}

# S3 にアプリ（artifacts/latest.json）があるか。
# 名指しで取り出すと、無いときに「無い」ではなく「権限が無い」が返りうるので、一覧で確かめる
function Test-AppArtifact([string]$Bucket, [string]$Region) {
    $n = Invoke-Aws s3api list-objects-v2 --region $Region --bucket $Bucket --prefix 'artifacts/latest.json' `
        --query "length(Contents[?Key=='artifacts/latest.json'] || ``[]``)" --output text
    return ($n -eq '1')
}

# 外部のコマンドを実行し、失敗したら止める
function Invoke-Native([string]$What) {
    $cmd = $args[0]
    $rest = @($args | Select-Object -Skip 1)
    & $cmd @rest
    if ($LASTEXITCODE -ne 0) { throw "$What に失敗しました" }
}

# 載せるときに、新しい版が出ていないかを知らせる（要件定義書 7.4）。止めはしない。
# Amazon Linux の最新のイメージを取ってきて、その版と、そこで入れられる Ruby の版を並べる
function Show-VersionNews {
    $current = Get-AmazonLinuxRelease
    try {
        & docker pull -q public.ecr.aws/amazonlinux/amazonlinux:2023 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'pull' }
        $probe = 'rpm -q --qf "%{VERSION}.%{RELEASE}\n" system-release | sed "s/\.amzn2023$//"; ' +
            'dnf -q list --available "ruby[0-9]*.[0-9]" 2>/dev/null | awk "NR>1 {print \$1, \$2}"'
        $lines = @(& docker run --rm public.ecr.aws/amazonlinux/amazonlinux:2023 bash -c $probe)
        if ($LASTEXITCODE -ne 0 -or -not $lines.Count) { throw 'run' }
    } catch {
        Write-Warn '新しい版が出ているかを調べられませんでした（ネットワークか Docker を確かめてください）。載せる作業は続けます。'
        return
    }
    $latest = $lines[0].Trim()
    $rubies = @($lines | Select-Object -Skip 1 | Where-Object { $_ })
    Write-Host "Amazon Linux: 使っている版 $current / 出ている最新 $latest"
    if ($rubies.Count) { Write-Host "Ruby（最新の Amazon Linux で入れられるもの）: $($rubies -join '、')" }
    if ($latest -ne $current) {
        Write-Warn "Amazon Linux の新しい版（$latest）が出ています。上げるときは .amazon-linux-version を書き換えます（今回はこのまま続けます）。"
    }
}

# PC でアプリを組み立て、S3 の artifacts/ に置く。
#   Rails：EC2 と同じ Amazon Linux の Docker で gem を組み立て、ソースと一緒に固める（build/）
#   画面：npm ci → npm run build → out の中身を固める
#   記録（latest.json）：それぞれの版の ID とチェックサム、組み立てたコミット、組み立てたときの OS と Ruby の版
function Publish-AppBuild([string]$Region = 'ap-northeast-1') {
    $bucket = (Get-PersistentOutputs).bucket_name
    $release = Get-AmazonLinuxRelease
    $mysqlVersion = Get-MySqlVersion

    Show-VersionNews

    $commit = (& git -C $RepoRoot rev-parse --short HEAD).Trim()
    $dirty = [bool](& git -C $RepoRoot status --porcelain)
    if ($dirty) {
        Write-Warn 'まだコミットしていない変更があります。その変更も含めて組み立てます（記録には +dirty と残します）。'
        $commit = "$commit+dirty"
    }

    $work = Join-Path ([System.IO.Path]::GetTempPath()) "$TempPrefix-build-$([guid]::NewGuid())"
    New-Item -ItemType Directory $work | Out-Null
    try {
        # Rails のソース。Git の対象のファイルだけを写す（.env や log、tmp のような、Git から外したものは運ばない）
        Write-Host 'Rails のソースを集めます'
        $src = Join-Path $work 'src'
        Push-Location $RepoRoot
        try {
            # core.quotepath=false：日本語などのファイル名を、記号に置き換えずにそのまま出させる
            $files = @(& git -c core.quotepath=false ls-files -co --exclude-standard -- backend)
            if ($LASTEXITCODE -ne 0 -or -not $files.Count) { throw 'Rails のファイルの一覧を作れませんでした' }
            foreach ($f in $files) {
                if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { continue } # 消してまだコミットしていないもの
                $dest = Join-Path $src $f.Substring('backend/'.Length)
                New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
                Copy-Item -LiteralPath $f $dest
            }
        } finally { Pop-Location }

        # DB の退避と復元に使う MySQL 公式の道具。RDS と同じ版の公式イメージから取り出す（要件定義書 7.4）
        Write-Host "DB の退避に使う道具を用意します（MySQL $mysqlVersion）"
        $tools = Join-Path $work 'tools'
        New-Item -ItemType Directory $tools | Out-Null
        Invoke-Native 'MySQL のイメージの取得' docker pull -q "mysql:$mysqlVersion" | Out-Null
        $container = (& docker create "mysql:$mysqlVersion").Trim()
        if ($LASTEXITCODE -ne 0) { throw 'MySQL のイメージからコンテナを作れませんでした' }
        try {
            Invoke-Native 'mysql の取り出し' docker cp "${container}:/usr/bin/mysql" (Join-Path $tools 'mysql')
            Invoke-Native 'mysqldump の取り出し' docker cp "${container}:/usr/bin/mysqldump" (Join-Path $tools 'mysqldump')
        } finally { & docker rm $container | Out-Null }

        Write-Host "Rails を組み立てます（Amazon Linux $release の Docker の中で）"
        $image = "booktracker-build:$release"
        Invoke-Native '組み立て用の Docker の用意' docker build -q --build-arg "AMAZON_LINUX_RELEASE=$release" -t $image $BuildDir | Out-Null
        $out = Join-Path $work 'out'
        New-Item -ItemType Directory $out | Out-Null
        # build-api.sh は改行を LF にして渡す（Windows で CRLF になっていても bash が読めるように）
        $script = Join-Path $work 'build-api.sh'
        [IO.File]::WriteAllText($script, ((Get-Content -Raw (Join-Path $BuildDir 'build-api.sh')) -replace "`r", ''))
        Invoke-Native 'Rails の組み立て' docker run --rm `
            -v "${src}:/src:ro" -v "${tools}:/tools:ro" -v "${out}:/out" -v "${script}:/build-api.sh:ro" `
            $image bash /build-api.sh
        $buildInfo = Get-Content -Raw (Join-Path $out 'build-info.json') | ConvertFrom-Json

        Write-Host '画面を組み立てます（npm ci → npm run build）'
        Push-Location (Join-Path $RepoRoot 'frontend')
        try {
            # npm では、取ってきた部品のスクリプトが動くので、MFA の一時的な鍵を外して実行する
            Invoke-WithoutEnv 'AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY', 'AWS_SESSION_TOKEN' {
                Invoke-Native 'npm ci' npm ci --no-audit --no-fund --loglevel=error
                Invoke-Native '画面の組み立て' npm run build --silent
            }
        } finally { Pop-Location }
        $web = Join-Path $work 'web.tar.gz'
        Invoke-Native '画面のファイルをまとめること' tar -czf $web -C (Join-Path $RepoRoot 'frontend\out') .

        Write-Host 'S3 に置きます'
        $apiInfo = Send-S3Object $bucket $Region 'artifacts/api.tar.gz' (Join-Path $out 'api.tar.gz')
        $webInfo = Send-S3Object $bucket $Region 'artifacts/web.tar.gz' $web
        $manifest = Join-Path $work 'latest.json'
        [ordered]@{
            built_at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
            commit   = $commit
            build    = $buildInfo
            api      = $apiInfo
            web      = $webInfo
        } | ConvertTo-Json -Depth 4 | Set-Content -Encoding ascii $manifest
        Send-S3Object $bucket $Region 'artifacts/latest.json' $manifest | Out-Null
        Write-Ok ("S3 に置きました（コミット {0}、Rails {1:N1} MB、画面 {2:N1} MB）" -f $commit, ($apiInfo.size / 1MB), ($webInfo.size / 1MB))
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# EC2 で、S3 のアプリを取り出して入れ替え、起動を確かめる。
# -Restore を付けると、アプリのファイルを置いた後、マイグレーションの前に、S3 のバックアップから DB を書き戻す（作業の始め）。
# 返り値: @{ Ok = 成功したか; Restore = 書き戻しの結果（ok / no_backup / skipped_not_empty。しなかったら空）; Last = 最後の行 }
function Install-AppOnServer([hashtable]$Out, [switch]$Restore) {
    $scripts = if ($Restore) { @('restore.sh', 'deploy.sh') } else { @('deploy.sh') }
    $r = Invoke-OnServer -Out $Out -ScriptName $scripts -Env @{ RESTORE = $(if ($Restore) { '1' } else { '0' }) }
    $restored = ''
    foreach ($line in ($r.Stdout -split "`n")) {
        if ($line -match '^RESTORE_RESULT (\w+)\s*$') { $restored = $Matches[1] }
    }
    return @{ Ok = ($r.Status -eq 'Success' -and $r.Last -eq 'DEPLOY_OK'); Restore = $restored; Last = $r.Last }
}

# EC2 が Session Manager / Run Command を受け付けるようになり、
# 起動直後の手順（ユーザーデータ：Ruby や nginx のインストールなど）が終わるまで待つ。
function Wait-ServerReady([hashtable]$Out) {
    $id = $Out.instance_id
    Write-Host "サーバー（$id）が命令を受け付けるようになるまで待ちます（数分かかることがあります）"
    $deadline = (Get-Date).AddMinutes(15)
    while ($true) {
        $ping = & aws ssm describe-instance-information --region $Out.region `
            --filters "Key=InstanceIds,Values=$id" `
            --query 'InstanceInformationList[0].PingStatus' --output text 2>$null
        if ($ping -eq 'Online') { break }
        if ((Get-Date) -gt $deadline) { throw 'サーバーが 15 分たっても命令を受け付けませんでした' }
        Start-Sleep -Seconds 10
    }
    Write-Host '起動直後の手順（ユーザーデータ）が終わるのを待ちます'
    $r = Invoke-OnServer -Out $Out -Body 'cloud-init status --wait > /dev/null; command -v ruby bundle nginx aws python3 > /dev/null' -Bare
    if ($r.Status -ne 'Success') { throw 'サーバーの準備が終わりませんでした（ユーザーデータが途中で止まった可能性。/var/log/cloud-init-output.log を確かめる）' }
    Write-Ok 'サーバーの準備ができました'
}

# EC2 の中で bash の手順を実行し、終わるまで待って、結果を返す。
#   -ScriptName  remote フォルダの .sh（複数なら、その順に common.sh の後ろにつなげて送る）
#   -Body        直接送る短い手順（-Bare と一緒に使う）
#   -Env         EC2 側に渡す環境変数
# 返り値: @{ Status = 'Success' など; Code = 終了コード; Output = 画面に出たもの; Last = 最後の行 }
function Invoke-OnServer {
    param(
        [hashtable]$Out,
        [string[]]$ScriptName,
        [string]$Body,
        [hashtable]$Env = @{},
        [switch]$Bare
    )

    $commands = New-ServerCommands -Out $Out -ScriptName $ScriptName -Body $Body -Env $Env -Bare:$Bare
    $paramFile = Join-Path ([System.IO.Path]::GetTempPath()) "$TempPrefix-ssm-$([guid]::NewGuid()).json"
    # 日本語を \uXXXX の形に置き換え、英数字だけのファイルにする。
    # Windows の AWS CLI は file:// のファイルを Windows の文字コード（日本語なら Shift_JIS 系）で
    # 読むため、UTF-8 の日本語がそのまま入っていると読めずに止まる。JSON の決まった書き方なので、
    # AWS 側では元の日本語に戻る。
    ConvertTo-ServerParameters $commands | Set-Content -Encoding ascii $paramFile
    try {
        $cmdId = Invoke-Aws ssm send-command --region $Out.region `
            --instance-ids $Out.instance_id --document-name AWS-RunShellScript `
            --parameters "file://$paramFile" --query 'Command.CommandId' --output text
    } finally {
        Remove-Item -LiteralPath $paramFile -ErrorAction SilentlyContinue
    }

    # 終わるまで待つ
    while ($true) {
        Start-Sleep -Seconds 3
        $inv = & aws ssm get-command-invocation --region $Out.region `
            --command-id $cmdId --instance-id $Out.instance_id --output json 2>$null
        if ($LASTEXITCODE -ne 0) { continue } # 送った直後は、まだ見つからないことがある
        $inv = $inv | ConvertFrom-Json
        if ($inv.Status -notin @('Pending', 'InProgress', 'Delayed')) { break }
    }

    $result = ConvertFrom-Invocation $inv
    if (-not $Bare) {
        if ($result.Stdout) { Write-Host $result.Stdout }
        if ($result.Stderr) { Write-Host $result.Stderr -ForegroundColor DarkGray }
    }
    return $result
}

# get-command-invocation の結果を、スクリプトが使う形にする。AWS には触らない。
# 手順の表示（標準出力）と、AWS が付け足す表示（エラー出力）を分けて扱う。
# 手順が 0 以外で終わると、AWS がエラー出力に「failed to run commands: exit status N」を
# 付け足す。結果の判断（BACKUP_OK など）は、手順の表示の最後の行（Last）だけで行う。
function ConvertFrom-Invocation($Inv) {
    $stdout = ConvertFrom-ServerOutput ([string]$Inv.StandardOutputContent).Trim()
    $stderr = ConvertFrom-ServerOutput ([string]$Inv.StandardErrorContent).Trim()
    $last = (($stdout -split "`n") | Where-Object { $_.Trim() } | Select-Object -Last 1)
    return @{
        Status = $Inv.Status
        Code   = $Inv.ResponseCode
        Stdout = $stdout
        Stderr = $stderr
        Output = (@($stdout, $stderr) | Where-Object { $_ }) -join "`n"
        Last   = if ($last) { $last.Trim() } else { '' }
    }
}

# Run Command の --parameters に渡す JSON を作る（英数字だけ）。AWS には触らない。
function ConvertTo-ServerParameters($Commands) {
    return @{ commands = $Commands; executionTimeout = @('1800') } |
        ConvertTo-Json -Depth 5 -EscapeHandling EscapeNonAscii
}

# EC2 に送る命令（Run Command の commands）を組み立てる。AWS には触らない。
function New-ServerCommands {
    param(
        [hashtable]$Out,
        [string[]]$ScriptName,
        [string]$Body,
        [hashtable]$Env = @{},
        [switch]$Bare
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    if (-not $Bare) {
        # common.sh が使う値。秘密情報そのものは渡さない（EC2 がパラメータストアから読む）。
        $vars = [ordered]@{
            REGION                = $Out.region
            BUCKET                = $Out.bucket_name
            DB_HOST               = $Out.db_endpoint
            DB_NAME               = $Out.db_name
            DB_USER               = $Out.db_username
            DB_PASSWORD_PARAM     = $Out.db_password_parameter
            SECRET_KEY_BASE_PARAM = $Out.secret_key_base_parameter
            OWNER_LOGIN_ID_PARAM  = $Out.owner_login_id_parameter
            OWNER_PASSWORD_PARAM  = $Out.owner_password_parameter
        }
        foreach ($k in $Env.Keys) { $vars[$k] = $Env[$k] }
        foreach ($k in $vars.Keys) {
            $value = [string]$vars[$k]
            if ($value -notmatch '^[\w./:@-]*$') { throw "EC2 に渡す値 $k に使えない文字が入っています" }
            $lines.Add("export $k='$value'")
        }
        foreach ($f in @('common.sh') + @($ScriptName)) {
            $text = Get-Content -Raw -Encoding utf8 (Join-Path $RemoteDir $f)
            foreach ($l in ($text -split "`r?`n")) { $lines.Add($l) }
        }
    } else {
        $lines.Add($Body)
    }

    # Run Command は sh で実行することがあるので、いったんファイルに書き、bash で実行する。
    $commands = [System.Collections.Generic.List[string]]::new()
    $commands.Add("cat > /tmp/booktracker-job.sh <<'BOOKTRACKER_EOF'")
    $commands.AddRange($lines)
    $commands.Add('BOOKTRACKER_EOF')
    # 実行して、画面に出たものを英数字だけの形（日本語は \uXXXX）にしてから返す。
    # Windows の AWS CLI は、返ってきた日本語を Windows の文字コードで出力するため、
    # 一部の文字（「表」「ソ」など）が JSON の \ と見分けがつかなくなり、受け取れなくなる。
    # PC 側で ConvertFrom-ServerOutput を使って日本語に戻す。
    $commands.Add('rc=0; bash /tmp/booktracker-job.sh > /tmp/booktracker-out.txt 2>&1 || rc=$?')
    $commands.Add('python3 -c ''import sys; sys.stdout.write(open("/tmp/booktracker-out.txt", encoding="utf-8", errors="replace").read().encode("ascii", "backslashreplace").decode("ascii"))''')
    $commands.Add('rm -f /tmp/booktracker-job.sh /tmp/booktracker-out.txt; exit $rc')
    return , $commands
}

# EC2 から返ってきた英数字だけの表示（\uXXXX など）を、日本語に戻す。
function ConvertFrom-ServerOutput([string]$Text) {
    if (-not $Text) { return $Text }
    $Text = [regex]::Replace($Text, '\\U([0-9a-fA-F]{8})',
        { param($m) [char]::ConvertFromUtf32([Convert]::ToInt32($m.Groups[1].Value, 16)) })
    $Text = [regex]::Replace($Text, '\\u([0-9a-fA-F]{4})',
        { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
    $Text = [regex]::Replace($Text, '\\x([0-9a-fA-F]{2})',
        { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
    return $Text
}
