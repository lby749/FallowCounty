# Isolated non-visual smoke or simulation check for the current packaged game.
param(
    [ValidateSet('smoke','barriers','world','needs','fight','senses','infra','midgame','remodel','vault','roadside','slotguard','trails','garage','contacts','pressure','walkout','build','ui','presets','onboarding','live_routes','archery','workshop','calendar','growth','county','climate','training','atlas','traits','population','camp','gates','afteryear','outskirts','lenses','car')]
    [string]$Case='barriers',
    [int]$Seed=7,
    [ValidateRange(0,5)][int]$Region=0
)
$ErrorActionPreference='Stop'
$stamp='FC-test-'+[guid]::NewGuid().ToString('N').Substring(0,10)
$work=Join-Path ([IO.Path]::GetTempPath()) $stamp
New-Item -Path $work -ItemType Directory | Out-Null
$binary=Join-Path $work 'FallowCounty.exe'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\build\FallowCounty.exe') -Destination $binary
$cfg="[application]"+[Environment]::NewLine+'config/custom_user_dir_name="'+$stamp+'"'
[IO.File]::WriteAllText((Join-Path $work 'override.cfg'),$cfg,[Text.UTF8Encoding]::new($false))
function Invoke-FallowCheck([string]$Name){
    $stdout=Join-Path $work ($Name+'.log')
    $stderr=Join-Path $work ($Name+'.err')
    $map = if (($Name -in @('growth','county')) -and $Region -eq 0) {1} else {$Region}
    $argsList=@('--headless','--audio-driver','Dummy','--',("--test="+$Name),("--seed="+$Seed),("--world="+$map),'--max=230')
    $startInfo=New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName=$binary
    $startInfo.WorkingDirectory=$work
    $startInfo.Arguments=$argsList -join ' '
    $startInfo.CreateNoWindow=$true
    $startInfo.WindowStyle=[System.Diagnostics.ProcessWindowStyle]::Hidden
    $startInfo.UseShellExecute=$false
    $startInfo.RedirectStandardOutput=$true
    $startInfo.RedirectStandardError=$true
    $startInfo.StandardOutputEncoding=[Text.Encoding]::UTF8
    $startInfo.StandardErrorEncoding=[Text.Encoding]::UTF8
    $proc=[Diagnostics.Process]::Start($startInfo)
    $readOut=$proc.StandardOutput.ReadToEndAsync()
    $readErr=$proc.StandardError.ReadToEndAsync()
    if (!$proc.WaitForExit(250000)){ $proc.Kill(); throw "Timeout in $Name" }
    $proc.WaitForExit()
    [IO.File]::WriteAllText($stdout,$readOut.Result,[Text.Encoding]::UTF8)
    [IO.File]::WriteAllText($stderr,$readErr.Result,[Text.Encoding]::UTF8)
    $raw=$readOut.Result+$readErr.Result
    Write-Host ("Process exit = "+$proc.ExitCode)
    Write-Output $raw
    if($proc.ExitCode -ne 0 -or $raw -cmatch 'ERROR:|TIMEOUT|  FAIL ' -or $raw -notmatch ('RESULT '+$Name+': [1-9][0-9]* passed, 0 failed')){ throw "See $work" }
}
Invoke-FallowCheck 'profile'
Invoke-FallowCheck $Case
Write-Host "Logs in $work. Isolated test profile in $env:APPDATA\$stamp."
