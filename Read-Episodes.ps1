param([Parameter(Mandatory=$true)][string]$ConfigPath,[switch]$IncludeText)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$source = [IO.Path]::GetFullPath($config.episodesPath)
if (!(Test-Path -LiteralPath $source -PathType Container)) { throw "Source folder unavailable: $source" }
$results = @(); $warnings = @(); $candidates = @()
function Read-Source($file) {
    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
    $episode = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -cne $hash) { throw "Source changed while reading: $($file.Name)" }
    if ($episode.novelId -ne $config.novelId -or !$episode.id) { throw "Unverified source identity: $($file.Name)" }
    if ($episode.order -lt 1 -or $episode.contentVersion -lt 0 -or !$episode.updatedAt) { throw "Invalid source metadata: $($file.Name)" }
    [pscustomobject]@{file=$file; episode=$episode; hash=$hash}
}
function Render-Body($episode) {
    $parts = [Collections.Generic.List[string]]::new()
    $expected = 0
    foreach ($block in $episode.blocks) {
        if ($block.order -ne $expected) { throw "Unexpected block order in episode $($episode.order)" }
        $expected++
        switch ($block.blockType) {
            'describe' { $parts.Add(([string]$block.text).Replace("`r`n","`n").Replace("`r","`n")) }
            'divider' { $parts.Add('***') }
            default { throw "Unsupported block type $($block.blockType) in episode $($episode.order)" }
        }
    }
    while ($parts.Count -gt 0 -and [string]::IsNullOrWhiteSpace($parts[$parts.Count-1])) { $parts.RemoveAt($parts.Count-1) }
    $out = [Text.StringBuilder]::new(); $prev = ''
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $v = $parts[$i]
        if ($i -gt 0) {
            $sep = if ($prev.TrimEnd().EndsWith([string][char]0x201d) -and $v.TrimStart().StartsWith([string][char]0x201c)) { "`n" } else { "`n`n`n" }
            [void]$out.Append($sep)
        }
        [void]$out.Append($v); $prev = $v
    }
    $out.ToString()
}
foreach ($file in Get-ChildItem -LiteralPath $source -File -Filter '*.mvle') {
    try { $candidates += Read-Source $file } catch { $warnings += $_.Exception.Message }
}
foreach ($group in ($candidates | Group-Object {$_.episode.id})) {
    $variants = @($group.Group | Sort-Object @{Expression={$_.episode.contentVersion};Descending=$true}, @{Expression={[datetime]$_.episode.updatedAt};Descending=$true})
    $winner = $variants[0]
    if ($variants.Count -gt 1) {
        $next = $variants[1]
        if ($winner.episode.contentVersion -eq $next.episode.contentVersion -and [datetime]$winner.episode.updatedAt -eq [datetime]$next.episode.updatedAt -and $winner.hash -cne $next.hash) { $warnings += "Ambiguous variants for $($group.Name)"; continue }
        if ([datetime]$winner.episode.updatedAt -lt [datetime]$next.episode.updatedAt) { $warnings += "Conflicting version and date for $($group.Name)"; continue }
    }
    $e=$winner.episode
    if ($e.episodeType -ne 0) { $warnings += "Non-main episode $($e.order) requires review"; continue }
    try { $body = Render-Body $e } catch { $warnings += $_.Exception.Message; continue }
    if ([string]::IsNullOrWhiteSpace($body)) { $warnings += "Empty episode $($e.order), skipped"; continue }
    $title = $config.tabTitleFormat -f [int]$e.order,([string]$e.title).Trim()
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $bodyHash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($body)))).Replace('-','') }
    finally { $sha.Dispose() }
    $entry = [ordered]@{order=[int]$e.order; episodeId=$e.id; title=$title; name=$winner.file.Name; path=$winner.file.FullName; hash=$winner.hash; bodyHash=$bodyHash; contentVersion=$e.contentVersion; updatedAt=$e.updatedAt; chars=$body.Length}
    if ($IncludeText) { $entry.text=$body }
    $results += [pscustomobject]$entry
}
$ambiguous = @($results | Group-Object order | Where-Object Count -gt 1 | ForEach-Object {[int]$_.Name})
foreach ($n in $ambiguous) { $warnings += "Multiple episode IDs at order $n" }
$results = @($results | Where-Object {$_.order -notin $ambiguous} | Sort-Object order)
$missing = @(); if ($results.Count) { $max=($results | Measure-Object order -Maximum).Maximum; $missing=@(1..$max | Where-Object {$_ -notin $results.order}) }
[pscustomobject]@{workTitle=$config.workTitle; novelId=$config.novelId; source=$source; episodes=$results; missing=$missing; warnings=$warnings} | ConvertTo-Json -Depth 12 -Compress
