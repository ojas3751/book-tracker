<#
.SYNOPSIS
アプリ（画面と Rails）を PC で組み立て、S3 に置いて、EC2 で入れ替える。

.DESCRIPTION
リポジトリのいちばん上のフォルダで、次のように実行する（人が打つ。AI は実行しない）:
    pwsh scripts/aws/deploy.ps1

使う場面:
  ・作業の途中で、直したアプリを AWS で確かめたいとき（サーバーは作り直さない。DB のデータもそのまま）
  ・初めてアプリを S3 に置くとき（AWS に何も作っていなくてもよい。次の start.ps1 で入る）

流れ:
  1. PC で組み立てる（Rails：EC2 と同じ Amazon Linux の Docker の中で、画面：npm run build）
     新しい版の Amazon Linux や Ruby が出ていれば、ここで知らせる（止めはしない）
  2. S3 の artifacts/ に、チェックサム付きで置く
  3. EC2 が動いていれば、EC2 で取り出して入れ替え、Rails が応答するまで待つ
     ・組み立てたときと EC2 で、Amazon Linux か Ruby の版が違えば、入れ替えずに止める
     ・DB の形を変える（マイグレーションがある）ときは、直前に DB の写しを EC2 の中に取る

apply / destroy はしない。料金がかかり始めることも止まることもない。
Docker（Docker Desktop）を起動しておく。
#>

. (Join-Path $PSScriptRoot 'lib.ps1')
Start-MfaSession

Write-Step '1/2 PC で組み立てて、S3 に置きます'
Publish-AppBuild

$out = Get-InfraOutputs
if (-not $out.instance_id) {
    Write-Host ''
    Write-Ok 'AWS にサーバーがまだ無いので、ここまでにします。次の start.ps1 で、このアプリが入ります。'
    exit 0
}

Write-Step '2/2 EC2 でアプリを入れ替えます'
Wait-ServerReady $out
$r = Install-AppOnServer $out
if (-not $r.Ok) {
    if ($r.Last -eq 'DEPLOY_VERSION_MISMATCH') {
        Write-Bad '組み立てたときと EC2 で、Amazon Linux か Ruby の版が違うので、入れ替えませんでした（上の表示）。'
        Write-Bad '.amazon-linux-version を書き換えたときは、EC2 も作り直します（stop.ps1 → start.ps1）。'
    } else {
        Write-Bad 'アプリの入れ替えに失敗しました。上の表示（Rails の記録）を確かめてください。'
    }
    exit 1
}
Write-Host ''
Write-Ok "入れ替えました。ブラウザで開いてください: $($out.web_url)"
