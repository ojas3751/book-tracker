<#
.SYNOPSIS
MFA の6桁の数字を入れて、今の PowerShell の画面で terraform や aws を書き込みありで使えるようにする。

.DESCRIPTION
terraform apply などを自分で打つとき（infra/persistent の最初の apply など）に使う。
PowerShell 7（pwsh）の画面で打つ。Windows に最初から入っている PowerShell 5.1 では構文エラーになる。
リポジトリのいちばん上のフォルダで、次のように実行する（人が打つ。AI は実行しない）:
    ./scripts/aws/login.ps1
「pwsh scripts/aws/login.ps1」と打つと、別のプロセスになって鍵が残らないので、上の形で打つ。
鍵はこの画面の環境変数にだけ残る。使い終わったら、画面を閉じる。
#>

. (Join-Path $PSScriptRoot 'lib.ps1')
Start-MfaSession
Write-Ok 'この画面で、書き込みのできる鍵を使えるようになりました（2時間）。使い終わったら画面を閉じてください。'
