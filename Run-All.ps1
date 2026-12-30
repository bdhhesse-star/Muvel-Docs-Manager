param([switch]$Verify)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$root=$PSScriptRoot
$works=Join-Path $root 'works'
if(!(Test-Path -LiteralPath $works)){return}
$configs=@(Get-ChildItem -LiteralPath $works -Directory|ForEach-Object {Join-Path $_.FullName 'config.json'}|Where-Object {Test-Path -LiteralPath $_})
$items=@(foreach($path in $configs){try{$c=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json;if($c.enabled -and $c.documentId){[pscustomobject]@{Path=$path;Config=$c}}}catch{Write-Warning 'Invalid configuration skipped.'}})
$dupes=@($items|Group-Object {$_.Config.documentId}|Where-Object Count -gt 1|ForEach-Object Name)
$exe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$failed=0
foreach($item in $items){
    if($item.Config.documentId -in $dupes){Write-Warning 'Duplicate destination skipped.';$failed++;continue}
    $params=@('-NoProfile','-NonInteractive','-ExecutionPolicy','RemoteSigned','-File',(Join-Path $root 'Sync-Work.ps1'),'-ConfigPath',$item.Path)
    if(!$Verify){$params+='-SkipUnchanged'}
    & $exe @params
    if($LASTEXITCODE -ne 0){$failed++}
}
if($failed){exit 1}
