param([switch]$SmokeTest)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$root=$PSScriptRoot;$works=Join-Path $root 'works';[void][IO.Directory]::CreateDirectory($works)
$psExe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
function Read-Config($path){Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json}
function Write-Config($path,$value){$tmp=$path+'.'+[guid]::NewGuid()+'.tmp';[IO.File]::WriteAllText($tmp,($value|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false));if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,$path+'.bak')}else{[IO.File]::Move($tmp,$path)}}
function Configs {foreach($d in Get-ChildItem -LiteralPath $works -Directory){$p=Join-Path $d.FullName 'config.json';if(Test-Path -LiteralPath $p){[pscustomobject]@{path=$p;config=(Read-Config $p)}}}}
function DocsId($url){if($url -match '^https://docs\.google\.com/document/d/([A-Za-z0-9_-]+)(?:/|\?|$)'){return $Matches[1]};throw 'Google Docs 문서 URL을 확인해 주세요.'}
function Assert-Destination($id,$novel){if(!$id){return};if(@(Configs|Where-Object {$_.config.documentId -eq $id -and $_.config.novelId -ne $novel}).Count){throw '다른 작품이 이미 이 문서를 사용합니다.'}}
function Discover-Source($folder){
    $p=[IO.Path]::GetFullPath($folder);$child=Join-Path $p 'episodes';if(Test-Path -LiteralPath $child -PathType Container){$p=$child}
    $files=@(Get-ChildItem -LiteralPath $p -File -Filter '*.mvle');if(!$files.Count){throw 'MVLE 원고가 없습니다. 작품의 episodes 폴더를 선택하세요.'}
    $first=Get-Content -LiteralPath $files[0].FullName -Raw -Encoding UTF8|ConvertFrom-Json
    if($first.novelId -notmatch '^[a-fA-F0-9-]{36}$'){throw '작품 ID를 확인할 수 없습니다.'}
    $name=if((Split-Path -Leaf $p) -eq 'episodes'){Split-Path -Leaf (Split-Path -Parent $p)}else{Split-Path -Leaf $p}
    [pscustomobject]@{path=$p;novelId=[string]$first.novelId;name=$name;fileCount=$files.Count}
}
function Ask-Text($caption,$default){
    $d=New-Object Windows.Forms.Form;$d.Text=$caption;$d.Size=New-Object Drawing.Size(630,155);$d.StartPosition='CenterParent';$d.FormBorderStyle='FixedDialog';$d.MaximizeBox=$false;$d.MinimizeBox=$false
    $input=New-Object Windows.Forms.TextBox;$input.SetBounds(16,18,580,28);$input.Text=$default;$input.Font=New-Object Drawing.Font('Malgun Gothic',11);$d.Controls.Add($input)
    $ok=New-Object Windows.Forms.Button;$ok.Text='확인';$ok.SetBounds(418,58,85,34);$ok.DialogResult='OK';$d.Controls.Add($ok);$cancel=New-Object Windows.Forms.Button;$cancel.Text='취소';$cancel.SetBounds(511,58,85,34);$cancel.DialogResult='Cancel';$d.Controls.Add($cancel);$d.AcceptButton=$ok;$d.CancelButton=$cancel
    try{if($d.ShowDialog($form) -eq 'OK'){return $input.Text.Trim()};return $null}finally{$d.Dispose()}
}
function Alert($message){[void][Windows.Forms.MessageBox]::Show($form,[string]$message,'Muvel Docs Manager','OK','Information')}
function Confirm($message){[Windows.Forms.MessageBox]::Show($form,[string]$message,'Muvel Docs Manager','YesNo','Question') -eq 'Yes'}
$form=New-Object Windows.Forms.Form;$form.Text='Muvel Docs Manager';$form.StartPosition='CenterScreen';$form.Size=New-Object Drawing.Size(1080,685);$form.MinimumSize=New-Object Drawing.Size(900,580);$form.BackColor=[Drawing.Color]::FromArgb(245,247,250);$form.Font=New-Object Drawing.Font('Malgun Gothic',10)
$head=New-Object Windows.Forms.Label;$head.Text='Muvel Docs Manager';$head.Font=New-Object Drawing.Font('Segoe UI',23,[Drawing.FontStyle]::Bold);$head.ForeColor=[Drawing.Color]::FromArgb(28,39,57);$head.SetBounds(24,20,650,45);$form.Controls.Add($head)
$sub=New-Object Windows.Forms.Label;$sub.Text='비공식 오픈소스 도구  ·  작품별 원고 백업  ·  한 문서에 회차별 탭';$sub.SetBounds(27,67,900,27);$sub.ForeColor=[Drawing.Color]::FromArgb(85,99,118);$form.Controls.Add($sub)
$bar=New-Object Windows.Forms.FlowLayoutPanel;$bar.SetBounds(24,104,1010,46);$bar.Anchor='Top, Left, Right';$bar.WrapContents=$false;$form.Controls.Add($bar)
function Button($text,$w,$primary=$false){$b=New-Object Windows.Forms.Button;$b.Text=$text;$b.Width=$w;$b.Height=36;$b.FlatStyle='Flat';$b.FlatAppearance.BorderColor=[Drawing.Color]::FromArgb(208,216,227);$b.Margin=New-Object Windows.Forms.Padding(0,0,8,0);$b.BackColor=if($primary){[Drawing.Color]::FromArgb(37,99,235)}else{[Drawing.Color]::White};$b.ForeColor=if($primary){[Drawing.Color]::White}else{[Drawing.Color]::FromArgb(28,39,57)};$bar.Controls.Add($b);$b}
$add=Button '＋ 작품 추가' 120 $true;$sync=Button '지금 동기화' 113;$open=Button '문서 열기' 100;$pause=Button '일시 중지 / 재개' 145;$schedule=Button '자동 예약 설치' 132;$auth=Button 'Google 연결' 108;$refresh=Button '새로고침' 92
$list=New-Object Windows.Forms.ListView;$list.View='Details';$list.FullRowSelect=$true;$list.GridLines=$false;$list.MultiSelect=$false;$list.HideSelection=$false;$list.SetBounds(24,156,1010,330);$list.Anchor='Top, Bottom, Left, Right';$list.BackColor=[Drawing.Color]::White
[void]$list.Columns.Add('작품',330);[void]$list.Columns.Add('회차',70);[void]$list.Columns.Add('상태',125);[void]$list.Columns.Add('최근 실행',465);$form.Controls.Add($list)
$detail=New-Object Windows.Forms.TextBox;$detail.Multiline=$true;$detail.ReadOnly=$true;$detail.ScrollBars='Vertical';$detail.BorderStyle='FixedSingle';$detail.BackColor=[Drawing.Color]::White;$detail.SetBounds(24,502,1010,105);$detail.Anchor='Bottom, Left, Right';$form.Controls.Add($detail)
$status=New-Object Windows.Forms.Label;$status.SetBounds(25,612,1008,23);$status.Anchor='Bottom, Left, Right';$status.ForeColor=[Drawing.Color]::FromArgb(85,99,118);$form.Controls.Add($status)
$script:process=$null;$script:job=$null
function Refresh-List {
    $list.Items.Clear()
    foreach($entry in @(Configs)){
        $c=$entry.config;$dir=Split-Path -Parent $entry.path;$map=Join-Path $dir 'mapping.json';$log=Join-Path $dir 'status.log';$count=0
        if(Test-Path -LiteralPath $map){$raw=Get-Content -LiteralPath $map -Raw -Encoding UTF8|ConvertFrom-Json;if($null -ne $raw){$count=@($raw).Count}}
        $last=if(Test-Path -LiteralPath $log){Get-Content -LiteralPath $log -Encoding UTF8 -Tail 1}else{'아직 실행되지 않음'}
        $state=if($last -match 'FAILED'){ '오류 확인' }elseif(!$c.documentId -or !$count){'연결 대기'}elseif($c.enabled){'자동 동기화'}else{'일시 중지'}
        $it=New-Object Windows.Forms.ListViewItem([string]$c.workTitle);[void]$it.SubItems.Add([string]$count);[void]$it.SubItems.Add($state);[void]$it.SubItems.Add([string]$last);$it.Tag=@{path=$entry.path;documentId=$c.documentId};if($state -eq '오류 확인'){$it.ForeColor=[Drawing.Color]::Firebrick};[void]$list.Items.Add($it)
    }
    $status.Text=if(Test-Path -LiteralPath (Join-Path $root 'google-auth.dpapi')){'인증 정보 저장됨 · PC 로그인 상태에서 예약 실행 · 원고는 Google Docs로 직접 전송'}else{'최초 1회 Google 연결이 필요합니다. README에서 Desktop OAuth 설정을 확인하세요.'}
}
function Selected {if(!$list.SelectedItems.Count){throw '먼저 작품을 선택하세요.'};$list.SelectedItems[0].Tag}
function Install-Schedule {
    $run=Join-Path $root 'Run-All.ps1';$cmd=('"{0}" -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "{1}"' -f $psExe,$run)
    $result=& schtasks.exe /Create /TN 'MuvelDocsManager-Public-Hourly' /SC HOURLY /MO 1 /TR $cmd /IT /F 2>&1
    if($LASTEXITCODE -ne 0){throw '예약 등록 실패. Windows 작업 스케줄러 권한 또는 설치 경로 길이를 확인하세요.'};$detail.Text='매시간 자동 예약이 설치되었습니다.'
}
function Set-Busy($value){foreach($b in @($add,$sync,$open,$pause,$schedule,$auth,$refresh)){$b.Enabled=!$value};$list.Enabled=!$value}
function Start-Worker($arguments,$entry,$enableAfter){
    if($script:process){throw '작업이 이미 실행 중입니다.'}
    $si=New-Object Diagnostics.ProcessStartInfo;$si.FileName=$psExe;$si.UseShellExecute=$false;$si.CreateNoWindow=$true;$si.RedirectStandardOutput=$true;$si.RedirectStandardError=$true;$si.StandardOutputEncoding=[Text.UTF8Encoding]::new($false);$si.StandardErrorEncoding=[Text.UTF8Encoding]::new($false)
    $all=@('-NoProfile','-ExecutionPolicy','RemoteSigned','-File',(Join-Path $root 'Sync-Work.ps1'))+$arguments
    $si.Arguments=($all|ForEach-Object{'"'+($_ -replace '"','\"')+'"'}) -join ' '
    $p=New-Object Diagnostics.Process;$p.StartInfo=$si;[void]$p.Start();$script:process=$p;$script:job=@{out=$p.StandardOutput.ReadToEndAsync();err=$p.StandardError.ReadToEndAsync();entry=$entry;enableAfter=$enableAfter};Set-Busy $true;$detail.Text='작업 중입니다. Google 인증 창이 열리면 승인을 완료하세요. 다른 동기화는 잠시 기다려 주세요.'
}
$timer=New-Object Windows.Forms.Timer;$timer.Interval=500;$timer.Add_Tick({
    if(!$script:process -or !$script:process.HasExited){return}
    $p=$script:process;$j=$script:job;$script:process=$null;$script:job=$null
    try{$detail.Text=($j.out.Result+"`r`n"+$j.err.Result).Trim();if($p.ExitCode -eq 0 -and $j.enableAfter){$c=Read-Config $j.entry;$c.enabled=$true;Write-Config $j.entry $c;try{Install-Schedule}catch{$detail.AppendText("`r`n"+$_.Exception.Message)}}}catch{$detail.AppendText("`r`n"+$_.Exception.Message)}finally{$p.Dispose();Set-Busy $false;Refresh-List}
});$timer.Start()
$add.Add_Click({try{
    if(!(Test-Path -LiteralPath (Join-Path $root 'google-auth.dpapi'))){throw '먼저 Google 연결에서 Desktop OAuth JSON을 선택하세요. README에 최초 설정 방법이 있습니다.'}
    $picker=New-Object Windows.Forms.FolderBrowserDialog;$picker.Description='뮤블 작품 폴더 또는 episodes 폴더 선택';if($picker.ShowDialog($form) -ne 'OK'){return};$source=Discover-Source $picker.SelectedPath;$picker.Dispose();$workDir=Join-Path $works $source.novelId;$path=Join-Path $workDir 'config.json'
    $c=$null;if(Test-Path -LiteralPath $path){$c=Read-Config $path;if((Test-Path -LiteralPath (Join-Path $workDir 'mapping.json')) -or (Test-Path -LiteralPath (Join-Path $workDir 'pending.json'))){throw '이미 동기화가 진행된 작품입니다. 목록에서 동기화하세요.'}}
    $title=Ask-Text 'Google Docs 문서 제목 확인' $(if($c){$c.workTitle}else{$source.name});if(!$title){return}
    $choice=[Windows.Forms.MessageBox]::Show($form,'새 Google Docs 문서를 만들까요? Yes = 새 문서 / No = 이미 이 앱에 접근 권한이 부여된 문서 URL 연결 / Cancel = 취소','문서 연결','YesNoCancel','Question');if($choice -eq 'Cancel'){return}
    $id='';$adopt=$false;if($choice -eq 'No'){$url=Ask-Text '기존 Google Docs 문서 URL' $(if($c -and $c.documentId){'https://docs.google.com/document/d/'+$c.documentId+'/edit'}else{''});if(!$url){return};$id=DocsId $url;Assert-Destination $id $source.novelId;$adopt=Confirm '선택한 문서가 완전히 비어 있다면 원고를 삽입해도 될까요? 기존 글이 있으면 일치할 때만 연결됩니다.'}elseif(($c -and $c.documentId) -or (Test-Path -LiteralPath (Join-Path $workDir 'create-intent.json'))){throw '이전에 문서 연결 또는 생성이 진행되었습니다. 중복 방지를 위해 기존 문서를 찾아 URL로 연결하세요.'}
    [void][IO.Directory]::CreateDirectory($workDir);$cfg=[ordered]@{workTitle=$title;novelId=$source.novelId;episodesPath=$source.path;tabTitleFormat='{0:000} {1}';documentId=$id;enabled=$false}
    $preview=Join-Path $workDir 'preview.json';Write-Config $preview $cfg
    $snapshot=& (Join-Path $root 'Read-Episodes.ps1') -ConfigPath $preview|ConvertFrom-Json
    if(!$snapshot.episodes.Count -or $snapshot.warnings.Count -or $snapshot.missing.Count){throw ('원고 검증 실패: '+(@($snapshot.warnings)+@($snapshot.missing) -join '; '))}
    if(!(Confirm ('작품: '+$title+"`n회차: "+$snapshot.episodes.Count+"`n대상: "+$(if($id){'기존 문서'}else{'새 문서'})+"`n연결하고 자동 동기화를 활성화할까요?"))){return}
    Write-Config $path $cfg;$argsList=@('-ConfigPath',$path);if(!$id){$argsList+='-CreateDocument'}elseif($adopt){$argsList+='-AdoptBlank'};Refresh-List;Start-Worker $argsList $path $true
}catch{Alert $_.Exception.Message}})
$sync.Add_Click({try{$item=Selected;$c=Read-Config $item.path;if(!$c.documentId){throw '작품 추가에서 기존 문서를 연결해 주세요.'};$firstVerification=!(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $item.path) 'mapping.json'));Start-Worker @('-ConfigPath',$item.path) $item.path $firstVerification}catch{Alert $_.Exception.Message}})
$open.Add_Click({try{$item=Selected;if(!$item.documentId){throw '연결된 문서가 없습니다.'};Start-Process ('https://docs.google.com/document/d/'+$item.documentId+'/edit')}catch{Alert $_.Exception.Message}})
$pause.Add_Click({try{$item=Selected;$c=Read-Config $item.path;if(!$c.documentId -or !(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $item.path) 'mapping.json'))){throw '먼저 원고 검증을 완료하세요.'};if($c.enabled){$c.enabled=$false;Write-Config $item.path $c;Refresh-List}else{Start-Worker @('-ConfigPath',$item.path) $item.path $true}}catch{Alert $_.Exception.Message}})
$schedule.Add_Click({try{Install-Schedule}catch{Alert $_.Exception.Message}})
$auth.Add_Click({try{$picker=New-Object Windows.Forms.OpenFileDialog;$picker.Filter='OAuth Desktop JSON (*.json)|*.json';$picker.InitialDirectory=Join-Path $env:USERPROFILE 'Downloads';if($picker.ShowDialog($form) -eq 'OK'){Start-Worker @('-AuthorizeOnly','-ClientJson',$picker.FileName) '' $false};$picker.Dispose()}catch{Alert $_.Exception.Message}})
$refresh.Add_Click({try{Refresh-List}catch{Alert $_.Exception.Message}})
$list.Add_SelectedIndexChanged({if($list.SelectedItems.Count){$item=$list.SelectedItems[0].Tag;$log=Join-Path (Split-Path -Parent $item.path) 'status.log';if(Test-Path -LiteralPath $log){$detail.Text=(Get-Content -LiteralPath $log -Encoding UTF8 -Tail 8)-join "`r`n"}}})
$form.Add_FormClosing({param($sender,$e) if($script:process){$e.Cancel=$true;Alert '동기화가 진행 중입니다. 완료 후 창을 닫아 주세요.'}})
Refresh-List
if($SmokeTest){$timer.Stop();$form.Dispose();Write-Output 'UI constructed successfully.';return}
[void]$form.ShowDialog();$timer.Stop();$timer.Dispose();$form.Dispose()
