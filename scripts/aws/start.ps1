<#
.SYNOPSIS
作業の始め：AWS にサーバーと DB を作り（apply）、S3 のバックアップから DB を書き戻して、アプリを起動する。

.DESCRIPTION
リポジトリのいちばん上のフォルダで、次のように実行する（人が打つ。AI は実行しない）:
    pwsh scripts/aws/start.ps1

流れ:
  1. terraform apply（作る予定の一覧を見て yes と入力する）
  2. サーバーが命令を受け付けるようになるまで待つ
  3. S3 にアプリがまだ無ければ、PC で組み立てて置く
  4. EC2 で、次の順に行う（scripts/aws/remote/deploy.sh）
     ・アプリのファイルを置く（DB を書き戻す道具もアプリと一緒に届く）
     ・DB が空なら、S3 の最新のバックアップから書き戻し、件数を照らし合わせる
       DB に表が既にあれば書き戻さない（既にあるデータを壊さないため）。バックアップがまだ無ければ、空の DB のまま始める
     ・DB の形を新しくする（マイグレーション）。ログインのユーザーを合わせる（owner:setup）
     ・Rails を起動し、画面を入れ替える
     書き戻しは、必ずマイグレーションの前に行う（先に表を作ると、「DB が空」の確認で書き戻せなくなるため）

ここから従量課金が始まる。作業の終わりには、必ず stop.ps1 を実行する。
#>

. (Join-Path $PSScriptRoot 'lib.ps1')
Start-MfaSession

Write-Step '1/4 AWS にサーバーと DB を作ります（terraform apply）'
Write-Warn 'ここから従量課金が始まります。作業の終わりには stop.ps1 を実行してください。'
& terraform "-chdir=$InfraDir" apply
if ($LASTEXITCODE -ne 0) {
    Write-Bad 'apply が完了しませんでした。アプリの起動には進みません。'
    exit 1
}
$out = Get-InfraOutputs
if (-not $out.instance_id) {
    Write-Bad 'サーバーが作られていません。アプリの起動には進みません。'
    exit 1
}

Write-Step '2/4 サーバーの準備を待ちます'
Wait-ServerReady $out

Write-Step '3/4 S3 にアプリがあるか確かめます'
if (Test-AppArtifact $out.bucket_name $out.region) {
    Write-Host 'S3 にアプリがあります（前回 deploy.ps1 で置いたもの）。それを使います。'
} else {
    Write-Warn 'S3 にアプリがまだ無いので、PC で組み立てて置きます。'
    Publish-AppBuild $out.region
}

Write-Step '4/4 DB を書き戻し、アプリ（画面と Rails）を起動します'
$r = Install-AppOnServer $out -Restore
switch ($r.Restore) {
    'ok' { Write-Ok 'DB を書き戻しました。件数も退避したときと一致しています。' }
    'no_backup' { Write-Warn 'バックアップがまだ無いので、空の DB のまま始めました。' }
    'skipped_not_empty' { Write-Warn 'DB に既にデータがあったので、書き戻しませんでした（前回の DB が残っていた可能性があります）。' }
}
if (-not $r.Ok) {
    if ($r.Last -eq 'DEPLOY_VERSION_MISMATCH') {
        Write-Bad '組み立てたときと EC2 で、Amazon Linux か Ruby の版が違います（上の表示）。deploy.ps1 で組み立て直してください。'
    } else {
        Write-Bad 'アプリの起動に失敗しました。上の表示（Rails の記録）を確かめてください。'
    }
    if (-not $r.Restore) {
        Write-Bad 'DB の書き戻しまで進んでいません。このまま stop.ps1 で退避すると、空の DB を退避しようとして、'
        Write-Bad '件数の確認で止まります（良いバックアップは守られます）。'
    }
    Write-Bad 'サーバーと DB は動いています（料金がかかっています）。直したら deploy.ps1、やめるなら stop.ps1 を実行してください。'
    exit 1
}

Write-Host ''
Write-Ok "準備ができました。ブラウザで開いてください: $($out.web_url)"
Write-Ok '作業の終わりには、必ず次を実行してください: pwsh scripts/aws/stop.ps1'
