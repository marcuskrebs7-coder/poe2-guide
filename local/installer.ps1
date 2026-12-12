# Installerer den lokale Infernalist-guide for den nuværende bruger.
# Kopierer filerne til %LOCALAPPDATA%\Infernalist-guide, laver genveje på skrivebordet og i startmenuen og starter guiden.
param([string]$Target = (Join-Path $env:LOCALAPPDATA 'Infernalist-guide'), [string[]]$LinkDirs, [switch]$NoStart)

$ErrorActionPreference = 'Stop'
$src = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
try {
  Write-Host 'Installerer Infernalist-guide ...'
  $srv = Join-Path $Target 'local\server.ps1'
  # Luk en guide, der allerede kører fra samme mappe, så filerne kan skiftes ud.
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine.Contains($srv) } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  New-Item -ItemType Directory -Force -Path (Join-Path $Target 'local') | Out-Null
  Copy-Item -LiteralPath (Join-Path $src 'infernalist-guide.html') -Destination $Target -Force
  Copy-Item -LiteralPath (Join-Path $src 'Start Infernalist-guide.cmd') -Destination $Target -Force
  Copy-Item -LiteralPath (Join-Path $src 'local\server.ps1') -Destination (Join-Path $Target 'local') -Force
  $vf = Join-Path $src 'local\version.txt'
  if (Test-Path -LiteralPath $vf) { Copy-Item -LiteralPath $vf -Destination (Join-Path $Target 'local') -Force }
  foreach ($f in @('infernalist-guide.html', 'Start Infernalist-guide.cmd', 'local\server.ps1')) { Unblock-File -LiteralPath (Join-Path $Target $f) -ErrorAction SilentlyContinue }

  $ps = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
          Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $LinkDirs) { $LinkDirs = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) }
  $ws = New-Object -ComObject WScript.Shell
  foreach ($d in $LinkDirs) {
    if (-not $d -or -not (Test-Path -LiteralPath $d)) { continue }
    $s = $ws.CreateShortcut((Join-Path $d 'Infernalist-guide.lnk'))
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
  Write-Host 'Start den med genvejen Infernalist-guide på skrivebordet eller i startmenuen.'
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
