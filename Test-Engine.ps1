$ErrorActionPreference='Stop';[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$root=$PSScriptRoot
$tok=$null;$err=$null;$ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'Sync-Work.ps1'),[ref]$tok,[ref]$err);if($err.Count){throw 'Syntax failure'}
$ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in @('Match-Plan','TabText','Hash-Text')},$true)|ForEach-Object {. ([scriptblock]::Create($_.Extent.Text))}
$config=[pscustomobject]@{workTitle='Test Novel';novelId='11111111-1111-1111-1111-111111111111'};$documentId='test-document'
function E($n,$body){[pscustomobject]@{order=$n;episodeId=('episode-'+$n);title=('00'+$n+' Title');name=('episode-'+$n+'.mvle');hash=(Hash-Text ('file'+$body));bodyHash=(Hash-Text $body);text=$body}}
function T($n,$title,$body){$p=@{tabId=('tab-'+$n);title=$title};if($n -ne 1){$p.index=$n-1};[pscustomobject]@{tabProperties=[pscustomobject]$p;documentTab=@{body=@{content=@(@{paragraph=@{elements=@(@{textRun=@{content=$body+"`n"}})};endIndex=$body.Length+2})}}}}
function Assert($ok,$message){if(!$ok){throw $message}}
$s=[pscustomobject]@{episodes=@((E 1 'Alpha'),(E 2 'Beta'),(E 3 'Gamma'))}
$d=[pscustomobject]@{documentId=$documentId;title=$config.workTitle;tabs=@((T 1 'Tab 1' ''))}
$seed=@(@{order=1;episodeId='episode-1';title='001 Title';tabId='tab-1'})
$plan=Match-Plan $s $d @() $seed;Assert ($plan.new.Count -eq 2 -and $plan.requests.Count -eq 2) 'Blank initialization failed.'
$d.tabs=@((T 1 'Tab 1' ''),(T 2 '002 Title' ''),(T 3 '003 Title' ''));$pending=$seed+@(@{order=2;episodeId='episode-2';title='002 Title'},@{order=3;episodeId='episode-3';title='003 Title'})
$plan=Match-Plan $s $d @() $pending;Assert ($plan.new.Count -eq 0 -and $plan.requests.Count -eq 4) 'Pending inserts failed.'
$d.tabs=@((T 1 '001 Title' 'Alpha'),(T 2 '002 Title' 'Beta'),(T 3 '003 Title' 'Gamma'))
$plan=Match-Plan $s $d @() $pending;Assert ($plan.requests.Count -eq 0 -and $plan.links.Count -eq 3) 'Readback failed.';$m=$plan.links
$s.episodes[1]=E 2 'Beta revised';$plan=Match-Plan $s $d $m @();Assert ($plan.requests.Count -eq 2 -and $plan.changed[0] -eq 2) 'Update failed.'
$d.tabs[1]=T 2 '002 Title' 'Manual edit';$blocked=$false;try{[void](Match-Plan $s $d $m @())}catch{$blocked=$_.Exception.Message -match 'Independent Docs edit'};Assert $blocked 'Conflict was not blocked.'
$d.tabs[1]=T 2 '002 Title' 'Beta';$s.episodes=@($s.episodes)+(E 4 'Delta');$plan=Match-Plan $s $d $m @();Assert ($plan.new.Count -eq 1 -and $plan.new[0].order -eq 4) 'Append failed.'
$d.tabs=@((T 1 'Unrelated' 'Protected text'));$blocked=$false;try{[void](Match-Plan $s $d @() @())}catch{$blocked=$true};Assert $blocked 'Unknown existing document was not blocked.'
[pscustomobject]@{psVersion=$PSVersionTable.PSVersion.ToString();blankDoc='PASS';pendingTabs='PASS';readback='PASS';update='PASS';conflictProtection='PASS';append='PASS';foreignDoc='PASS'}|ConvertTo-Json