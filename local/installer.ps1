# Installerer den lokale PoE2-guide for den nuværende bruger.
# Kopierer filerne til %LOCALAPPDATA%\PoE2-guide, laver genveje på skrivebordet og i startmenuen og starter guiden.
param([string]$Target = (Join-Path $env:LOCALAPPDATA 'PoE2-guide'), [string[]]$LinkDirs, [switch]$NoStart)

$ErrorActionPreference = 'Stop'
$src = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
try {
  Write-Host 'Installerer PoE2-guide ...'
  $srv = Join-Path $Target 'local\server.ps1'
  # Guiden hed før Infernalist-guide. Er den installeret under det navn, flyttes afkrydsningerne (browserprofilen) med, og den gamle udgave fjernes.
  $oldDir = Join-Path (Split-Path -Parent $Target) 'Infernalist-guide'
  $oldLinks = @(); foreach ($d in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) { if ($d) { $oldLinks += (Join-Path $d 'Infernalist-guide.lnk') } }
  if ((Test-Path -LiteralPath (Join-Path $oldDir 'local\server.ps1')) -and $oldDir -ne $Target) {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
      Where-Object { $_.CommandLine -and $_.CommandLine.Contains((Join-Path $oldDir 'local\server.ps1')) } |
      ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 1
    $oldProf = Join-Path $oldDir 'local\browser-profil'
    if ((Test-Path -LiteralPath $oldProf) -and -not (Test-Path -LiteralPath (Join-Path $Target 'local\browser-profil'))) {
      New-Item -ItemType Directory -Force -Path (Join-Path $Target 'local') | Out-Null
      Move-Item -LiteralPath $oldProf -Destination (Join-Path $Target 'local') -ErrorAction SilentlyContinue
    }
    foreach ($l in $oldLinks) { Remove-Item -LiteralPath $l -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $oldDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host 'Den gamle Infernalist-guide er flyttet over.'
  }
  # Luk en guide, der allerede kører fra samme mappe, så filerne kan skiftes ud.
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine.Contains($srv) } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  New-Item -ItemType Directory -Force -Path (Join-Path $Target 'local') | Out-Null
  Copy-Item -LiteralPath (Join-Path $src 'infernalist-guide.html') -Destination $Target -Force
  Copy-Item -LiteralPath (Join-Path $src 'Start PoE2-guide.cmd') -Destination $Target -Force
  Copy-Item -LiteralPath (Join-Path $src 'local\server.ps1') -Destination (Join-Path $Target 'local') -Force
  $vf = Join-Path $src 'local\version.txt'
  if (Test-Path -LiteralPath $vf) { Copy-Item -LiteralPath $vf -Destination (Join-Path $Target 'local') -Force }
  foreach ($f in @('infernalist-guide.html', 'Start PoE2-guide.cmd', 'local\server.ps1')) { Unblock-File -LiteralPath (Join-Path $Target $f) -ErrorAction SilentlyContinue }

  $ps = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
          Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $LinkDirs) { $LinkDirs = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) }
  $ws = New-Object -ComObject WScript.Shell
  foreach ($d in $LinkDirs) {
    if (-not $d -or -not (Test-Path -LiteralPath $d)) { continue }
    $s = $ws.CreateShortcut((Join-Path $d 'PoE2-guide.lnk'))
    $s.TargetPath = $ps
    $s.Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$srv`""
    $s.WorkingDirectory = $Target
    $s.WindowStyle = 7
    $s.Description = 'Path of Exile 2-guide, der følger spillets logfil'
    if ($edge) { $s.IconLocation = "$edge,0" }
    $s.Save()
  }
  Write-Host ''
  Write-Host 'Færdig. Guiden ligger i' $Target -ForegroundColor Green
  Write-Host 'Start den med genvejen PoE2-guide på skrivebordet eller i startmenuen.'
  Write-Host 'Guiden opdaterer sig selv fra nettet, hver gang den starter.'
  if (-not $NoStart) {
    Write-Host 'Guiden åbner nu.'
    Start-Process -FilePath $ps -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$srv`""
  }
} catch {
  Write-Host ''
  Write-Host "Installationen fejlede: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
