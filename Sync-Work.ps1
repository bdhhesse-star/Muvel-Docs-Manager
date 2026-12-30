param([string]$ConfigPath,[string]$ClientJson,[switch]$AuthorizeOnly,[switch]$CreateDocument,[switch]$CheckOnly,[switch]$SkipUnchanged,[switch]$AdoptBlank)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$root=$PSScriptRoot
$authFile=Join-Path $root 'google-auth.dpapi'
if(!$AuthorizeOnly){
    if(!$ConfigPath){throw 'Work configuration required.'}
    $config=Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8|ConvertFrom-Json
    $workDir=Split-Path -Parent ([IO.Path]::GetFullPath($ConfigPath))
    if($config.novelId -notmatch '^[a-fA-F0-9-]{36}$'){throw 'Invalid novel ID.'}
    $mappingFile=Join-Path $workDir 'mapping.json';$pendingFile=Join-Path $workDir 'pending.json'
    $logFile=Join-Path $workDir 'status.log';$intentFile=Join-Path $workDir 'create-intent.json'
    $documentId=[string]$config.documentId
    if($documentId -and $documentId -notmatch '^[A-Za-z0-9_-]+$'){throw 'Invalid Google document ID.'}
    if(!$documentId -and !$CreateDocument){throw 'No destination document configured.'}
}else{$logFile=Join-Path $root 'auth-status.log'}
function Save-Json($path,$value){
    $tmp=$path+'.'+[guid]::NewGuid()+'.tmp'; [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $value -Depth 100),[Text.UTF8Encoding]::new($false))
    if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,$path+'.'+[guid]::NewGuid()+'.bak')}else{[IO.File]::Move($tmp,$path)}
}
function Log($message){$line=('{0:o} {1}' -f (Get-Date),$message); Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8; Write-Output $line}
function B64Url([byte[]]$bytes){[Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','-').Replace('/','_')}
function RandomBytes([int]$n){$bytes=New-Object byte[] $n;$rng=[Security.Cryptography.RandomNumberGenerator]::Create();try{$rng.GetBytes($bytes)}finally{$rng.Dispose()};return ,$bytes}
function FormEncode($values){($values.GetEnumerator()|ForEach-Object { [Uri]::EscapeDataString([string]$_.Key)+'='+[Uri]::EscapeDataString([string]$_.Value) }) -join '&'}
function Get-Token($payload){
    try{Invoke-RestMethod -Method Post -Uri 'https://oauth2.googleapis.com/token' -ContentType 'application/x-www-form-urlencoded' -Body (FormEncode $payload) -TimeoutSec 45}
    catch{throw 'Google OAuth token request failed. Verify the desktop client and authorization; run -Authorize again if revoked.'}
}
function Authorize-Google {
    if(!$ClientJson -or !(Test-Path -LiteralPath $ClientJson -PathType Leaf)){throw 'Supply the downloaded desktop OAuth client JSON with -ClientJson.'}
    $c=(Get-Content -LiteralPath $ClientJson -Raw -Encoding UTF8|ConvertFrom-Json).installed
    if(!$c.client_id -or !$c.client_secret){throw 'Desktop OAuth client JSON (installed) is required.'}
    $verifier=B64Url (RandomBytes 64); $state=B64Url (RandomBytes 32)
    $sha=[Security.Cryptography.SHA256]::Create();try{$challenge=B64Url ($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier)))}finally{$sha.Dispose()}
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0);$listener.Start()
    $redirect='http://127.0.0.1:'+([Net.IPEndPoint]$listener.LocalEndpoint).Port+'/'
    $auth='https://accounts.google.com/o/oauth2/v2/auth?'+(FormEncode @{client_id=$c.client_id;redirect_uri=$redirect;response_type='code';scope='https://www.googleapis.com/auth/drive.file';access_type='offline';prompt='consent';state=$state;code_challenge=$challenge;code_challenge_method='S256'})
    try{
        try{Start-Process $auth -ErrorAction Stop}catch{throw 'Unable to open the authorization browser.'}
        Write-Host 'Approve access in the Google browser window. The authorization is never printed or uploaded.'
        $accept=$listener.AcceptTcpClientAsync();if(!$accept.Wait(180000)){throw 'Authorization timed out.'}
        $client=$accept.Result
        try{
            $client.ReceiveTimeout=10000;$stream=$client.GetStream();$reader=New-Object IO.StreamReader($stream)
            $line=$reader.ReadLine();if($line -notmatch '^GET (/[^ ]*) HTTP/'){throw 'Unexpected callback.'}
            $callback=[Uri]($redirect.TrimEnd('/')+$Matches[1]);$query=@{}
            foreach($pair in $callback.Query.TrimStart('?').Split('&')){$items=$pair.Split('=',2);if($items.Count -eq 2){$query[[Uri]::UnescapeDataString($items[0])]=[Uri]::UnescapeDataString($items[1])}}
            if($query.state -cne $state -or !$query.code){throw 'Authorization declined or invalid callback.'}
            $answer=[Text.Encoding]::UTF8.GetBytes('HTTP/1.1 200 OK' + "`r`nContent-Type: text/plain; charset=utf-8`r`nConnection: close`r`n`r`n" + 'Authorization received. Return to the sync window.')
            $stream.Write($answer,0,$answer.Length)
        }finally{$client.Dispose()}
        $token=Get-Token @{client_id=$c.client_id;client_secret=$c.client_secret;code=$query.code;code_verifier=$verifier;redirect_uri=$redirect;grant_type='authorization_code'}
        if(!$token.refresh_token){throw 'No offline refresh token was granted.'}
        $secure=ConvertTo-SecureString -String (@{client_id=$c.client_id;client_secret=$c.client_secret;refresh_token=$token.refresh_token}|ConvertTo-Json -Compress) -AsPlainText -Force
        [IO.File]::WriteAllText($authFile,($secure|ConvertFrom-SecureString),[Text.Encoding]::ASCII)
        Write-Host 'Authorization saved using Windows user-bound DPAPI.'
    }finally{$listener.Stop()}
}
function Get-AccessToken{
    if(!(Test-Path -LiteralPath $authFile)){throw 'Google authorization required. Run -Authorize -ClientJson <desktop client JSON> first.'}
    $secure=Get-Content -LiteralPath $authFile -Raw|ConvertTo-SecureString
    $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try{$auth=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)|ConvertFrom-Json}finally{[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)}
    $token=Get-Token @{client_id=$auth.client_id;client_secret=$auth.client_secret;refresh_token=$auth.refresh_token;grant_type='refresh_token'}
    if(!$token.access_token){throw 'No Google access token received.'};$token.access_token
}
function Read-Snapshot([switch]$Text){
    $s=if($Text){& (Join-Path $root 'Read-Episodes.ps1') -ConfigPath $ConfigPath -IncludeText|ConvertFrom-Json}else{& (Join-Path $root 'Read-Episodes.ps1') -ConfigPath $ConfigPath|ConvertFrom-Json}
    if($s.novelId -ne $config.novelId -or $s.episodes.Count -lt 1 -or $s.warnings.Count -or $s.missing.Count){throw 'Source identity, duplicate, unsupported, missing or empty episode detected. No write.'};$s
}
function Get-Doc($token){try{Invoke-RestMethod -Method Get -Uri ('https://docs.googleapis.com/v1/documents/'+$documentId+'?includeTabsContent=true') -Headers @{Authorization='Bearer '+$token} -TimeoutSec 90}catch{throw 'Google Docs read failed. Verify access and network.'}}
function Batch($token,$revision,$requests){
    if(!$revision -or !$requests.Count){throw 'Missing revision or requests.'}
    $payload=@{writeControl=@{requiredRevisionId=$revision};requests=@($requests)}|ConvertTo-Json -Depth 100 -Compress
    try{Invoke-RestMethod -Method Post -Uri ('https://docs.googleapis.com/v1/documents/'+$documentId+':batchUpdate') -Headers @{Authorization='Bearer '+$token} -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($payload)) -TimeoutSec 120}catch{throw 'Google Docs update failed or revision changed. No automatic retry.'}
}
function Hash-Text([string]$text){$sha=[Security.Cryptography.SHA256]::Create();try{([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)))).Replace('-','')}finally{$sha.Dispose()}}
function TabText($tab){
    $builder=[Text.StringBuilder]::new()
    foreach($p in $tab.documentTab.body.content){
        if($p.sectionBreak){continue};if(!$p.paragraph){throw 'Unexpected non-paragraph content.'}
        foreach($element in $p.paragraph.elements){if(!$element.textRun){throw 'Unexpected non-text element.'};[void]$builder.Append($element.textRun.content)}
    }
    $value=$builder.ToString(); if(!$value.EndsWith("`n")){throw 'Mandatory final newline missing.'};$value.Substring(0,$value.Length-1)
}
function Match-Plan($snapshot,$doc,$map,$pending){
    if($doc.documentId -ne $documentId -or $doc.title -cne $config.workTitle){throw 'Destination identity differs from configured title and ID.'}
    if(@($doc.tabs|Where-Object {$_.childTabs.Count}).Count){throw 'Unexpected nested tabs.'}
    if($doc.tabs.Count -gt $snapshot.episodes.Count -or $map.Count -gt $snapshot.episodes.Count){throw 'Source appears incomplete; no write.'}
    # Google may omit the default zero-valued index of the first tab.
    # Validate the actual array position and all explicit indexes before writing.
    for($i=0;$i -lt $doc.tabs.Count;$i++){
        $p=$doc.tabs[$i].tabProperties
        if(!$p.tabId -or (($null -eq $p.index) -and $i -ne 0) -or (($null -ne $p.index) -and [int]$p.index -ne $i)){throw ('Unexpected tab index at '+($i+1))}
    }
    $req=@();$new=@();$links=@();$changed=@()
    foreach($e in $snapshot.episodes){
        $m=@($map|Where-Object {$_.episodeId -eq $e.episodeId});if($m.Count -gt 1){throw 'Duplicate episode mapping.'}
        if($m.Count){
            $t=@($doc.tabs|Where-Object {$_.tabProperties.tabId -eq $m[0].tabId})
            if($t.Count -ne 1 -or $m[0].order -ne $e.order -or $doc.tabs.Count -lt $e.order -or $doc.tabs[$e.order-1].tabProperties.tabId -ne $m[0].tabId){throw ('Mapped tab conflict at '+$e.order)}
            $t=$t[0]
        }else{
            $t=@();if($doc.tabs.Count -ge $e.order){$t=@($doc.tabs[$e.order-1])}
            if(!$t.Count){$new+= $e;continue}
            if($t.Count -ne 1){throw ('Unmapped tab conflict at '+$e.order)}
            $t=$t[0]; $old=TabText $t
            $seed=@($pending|Where-Object {$_.episodeId -eq $e.episodeId -and $_.order -eq $e.order -and $_.title -ceq $e.title -and (!$_.tabId -or $_.tabId -eq $t.tabProperties.tabId)})
            $initial=($old -eq '' -and $seed.Count -eq 1 -and $seed[0].tabId -eq $t.tabProperties.tabId)
            if($t.tabProperties.title -cne $e.title -and !$initial){throw ('Unmapped tab title conflict at '+$e.order)}
            if($old -cne $e.text -and !($old -eq '' -and $seed.Count -eq 1)){throw ('Unverified existing tab at '+$e.order)}
        }
        $tp=$t.tabProperties;$text=TabText $t
        if($m.Count -and $text -cne $e.text -and (Hash-Text $text) -cne $m[0].bodyHash){throw ('Independent Docs edit detected at '+$e.order+'; no overwrite.')}
        if($m.Count -and $tp.title -cne $e.title -and $tp.title -cne $m[0].title){throw ('Independent Docs title edit at '+$e.order+'; no overwrite.')}
        if($text -cne $e.text){
            $end=[int]$t.documentTab.body.content[-1].endIndex-1
            if($end -gt 1){$req+=@{deleteContentRange=@{range=@{tabId=$tp.tabId;startIndex=1;endIndex=$end}}}}
            $req+=@{insertText=@{location=@{tabId=$tp.tabId;index=1};text=$e.text}};$changed+=$e.order
        }
        if($tp.title -cne $e.title){$req+=@{updateDocumentTabProperties=@{tabProperties=@{tabId=$tp.tabId;title=$e.title};fields='title'}};$changed+=$e.order}
        $links+=@{episodeId=$e.episodeId;tabId=$tp.tabId;order=$e.order;title=$e.title;name=$e.name;hash=$e.hash;bodyHash=$e.bodyHash}
    }
    if(@($links.tabId|Sort-Object -Unique).Count -ne $links.Count){throw 'Duplicate destination link.'}
    [pscustomobject]@{requests=$req;new=$new;links=$links;changed=@($changed|Sort-Object -Unique)}
}
$mutex=[Threading.Mutex]::new($false,('Local\MuvelDocsManager_'+$(if($AuthorizeOnly){'Auth'}else{$config.novelId})))
if(!$mutex.WaitOne(0)){throw 'Another sync is already running.'}
try{
    if($AuthorizeOnly){Authorize-Google;Log 'Authorization saved.';return}
    $snapshot=Read-Snapshot -Text
    # Windows PowerShell 5 emits a JSON array as a single pipeline object.
    # Assign first, then normalize to a flat array in both PS5 and PS7.
    $map=@();if(Test-Path -LiteralPath $mappingFile){$mapRaw=Get-Content -LiteralPath $mappingFile -Raw -Encoding UTF8|ConvertFrom-Json;if($null -ne $mapRaw){$map=@($mapRaw)}}
    $pending=@();if(Test-Path -LiteralPath $pendingFile){$pendingRaw=Get-Content -LiteralPath $pendingFile -Raw -Encoding UTF8|ConvertFrom-Json;if($null -ne $pendingRaw){$pending=@($pendingRaw)}}
    if($SkipUnchanged -and $documentId -and !$pending.Count -and $map.Count -eq $snapshot.episodes.Count){
        $diff=@($snapshot.episodes|Where-Object {$e=$_;!($map|Where-Object {$_.episodeId -eq $e.episodeId -and $_.order -eq $e.order -and $_.title -ceq $e.title -and $_.bodyHash -ceq $e.bodyHash})})
        if(!$diff.Count){Log ('Unchanged: {0} episodes; no API request.' -f $map.Count);return}
    }
    $token=Get-AccessToken
    if(!$documentId){
        if(Test-Path -LiteralPath $intentFile){throw 'Previous creation attempt is unresolved. Check Drive before linking; no duplicate document will be created.'}
        Save-Json $intentFile @{title=$config.workTitle;novelId=$config.novelId;started=(Get-Date).ToString('o')}
        try{$created=Invoke-RestMethod -Method Post -Uri 'https://docs.googleapis.com/v1/documents' -Headers @{Authorization='Bearer '+$token} -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes((@{title=$config.workTitle}|ConvertTo-Json -Compress))) -TimeoutSec 60}catch{throw 'Document creation failed or response was lost. Check Drive before retrying.'}
        $documentId=[string]$created.documentId;if($documentId -notmatch '^[A-Za-z0-9_-]+$'){throw 'Creation response did not contain a valid document ID.'}
        $doc=Get-Doc $token
        if($doc.title -cne $config.workTitle -or $doc.tabs.Count -ne 1 -or (TabText $doc.tabs[0]) -ne ''){throw 'New document is not the expected empty document.'}
        $first=$snapshot.episodes[0];$pending=@(@{episodeId=$first.episodeId;order=1;title=$first.title;tabId=$doc.tabs[0].tabProperties.tabId});Save-Json $pendingFile $pending
        $config.documentId=$documentId;Save-Json $ConfigPath $config
        Log ('Created document: https://docs.google.com/document/d/'+$documentId+'/edit')
    }
    $doc=Get-Doc $token
    if($AdoptBlank -and !$map.Count -and !$pending.Count -and $doc.title -ceq $config.workTitle -and $doc.tabs.Count -eq 1 -and (TabText $doc.tabs[0]) -eq ''){
        $first=$snapshot.episodes[0];$pending=@(@{episodeId=$first.episodeId;order=1;title=$first.title;tabId=$doc.tabs[0].tabProperties.tabId});Save-Json $pendingFile $pending
    }
    $plan=Match-Plan $snapshot $doc $map $pending
    if($CheckOnly){Log ('Check only: source={0}; destination={1}; changed={2}; new={3}' -f $snapshot.episodes.Count,$doc.tabs.Count,($plan.changed -join ','),($plan.new.order -join ','));return}
    $changed=@($plan.changed);$newOrders=@($plan.new.order)
    if($plan.new.Count){
        foreach($e in $plan.new){$pending=@($pending|Where-Object {$_.episodeId -ne $e.episodeId});$pending+=@{episodeId=$e.episodeId;order=$e.order;title=$e.title}}
        Save-Json $pendingFile $pending
        $requests=@($plan.new|ForEach-Object {@{addDocumentTab=@{tabProperties=@{title=$_.title;index=($_.order-1)}}}})
        [void](Batch $token $doc.revisionId $requests)
        $doc=Get-Doc $token;$plan=Match-Plan $snapshot $doc $map $pending
        if($plan.new.Count){throw 'New tabs did not verify.'}
    }
    if($plan.requests.Count){[void](Batch $token $doc.revisionId $plan.requests);$doc=Get-Doc $token}
    $verify=Match-Plan $snapshot $doc $map $pending
    if($verify.requests.Count -or $verify.new.Count -or $doc.tabs.Count -ne $snapshot.episodes.Count){throw 'Destination readback does not match source.'}
    $fresh=Read-Snapshot; foreach($e in $snapshot.episodes){$f=@($fresh.episodes|Where-Object episodeId -eq $e.episodeId);if($f.Count -ne 1 -or $f[0].hash -cne $e.hash){throw 'Source changed during sync; rerun to reconcile.'}}
    $oldJson=ConvertTo-Json -InputObject @($map) -Depth 20 -Compress;$newJson=ConvertTo-Json -InputObject @($verify.links) -Depth 20 -Compress
    if($oldJson -cne $newJson){Save-Json $mappingFile @($verify.links)};if($pending.Count){Save-Json $pendingFile @()}
    Log ('Verified {0} tabs; changed={1}; added={2}.' -f $verify.links.Count,($changed -join ','),($newOrders -join ','))
}catch{Log ('FAILED: '+$_.Exception.Message);exit 1}finally{$mutex.ReleaseMutex();$mutex.Dispose()}
