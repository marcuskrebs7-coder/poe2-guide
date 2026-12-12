# PoE2-guide, lokal udgave.
# Folger Path of Exile 2's Client.txt og udklipsholderen og serverer guiden paa http://localhost.
# Starter guiden i et Edge-vindue (app-tilstand) og lukker selv, naar vinduet lukkes.
param([int]$Port = 8765, [switch]$NoBrowser, [switch]$NoUpdate, [string]$UpdatedFrom)

$ErrorActionPreference = 'Stop'
$here  = Split-Path -Parent $MyInvocation.MyCommand.Path
$html  = Join-Path (Split-Path -Parent $here) 'infernalist-guide.html'
$logf  = Join-Path $here 'server.log'
function Write-Log($t) { try { Add-Content -LiteralPath $logf -Value ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $t) -Encoding UTF8 } catch {} }
Set-Content -LiteralPath $logf -Value '' -Encoding UTF8

# ---------- Selvopdatering ----------
# Ved hver start: henter version.json fra GitHub. Er der en nyere version, hentes guiden og programmet,
# tjekkes mod SHA-256 i version.json og skiftes ud. Er programmet selv nyt, startes det nye, og dette stopper.
# Udviklermappen (med tools\byg-data.js) opdateres aldrig, for den er kilden.
$updUrl = 'https://raw.githubusercontent.com/marcuskrebs7-coder/poe2-guide/main/'
$verf = Join-Path $here 'version.txt'
$script:ver = ''; if (Test-Path -LiteralPath $verf) { $script:ver = ([IO.File]::ReadAllText($verf)).Trim() }
$script:updated = ''; if ($UpdatedFrom -ne '') { $script:updated = $script:ver; Write-Log "Opdateret fra '$UpdatedFrom' til $($script:ver)" }
$script:updErr = ''
$script:dev = Test-Path -LiteralPath (Join-Path (Split-Path -Parent $here) 'tools\byg-data.js')
if (-not $script:dev -and -not $NoUpdate) {
  $tmp = Join-Path $here 'opdatering'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    # Den nyeste commit findes via GitHubs API, og filerne hentes fra netop den commit. Så kan GitHubs cache (5 minutter) aldrig give en gammel fil.
    $base = $updUrl
    try {
      $cr = Invoke-WebRequest -UseBasicParsing -TimeoutSec 6 -Uri 'https://api.github.com/repos/marcuskrebs7-coder/poe2-guide/commits/main' -Headers @{ Accept = 'application/vnd.github.sha' } -UserAgent 'poe2-guide'
      $sha = [Text.Encoding]::ASCII.GetString($cr.RawContentStream.ToArray()).Trim()
      if ($sha -match '^[0-9a-f]{40}$') { $base = $updUrl.Replace('/main/', "/$sha/") }
    } catch { Write-Log "GitHubs API svarede ikke ($($_.Exception.Message)). Bruger main." }
    $raw = Invoke-WebRequest -UseBasicParsing -TimeoutSec 6 -Uri ($base + 'version.json') -UserAgent 'poe2-guide'
    $vj = [Text.Encoding]::UTF8.GetString($raw.RawContentStream.ToArray()) | ConvertFrom-Json
    $nv = [string]$vj.v
    if ($nv -match '^\d{8}-\d{4}$' -and [string]::CompareOrdinal($nv, $script:ver) -gt 0) {
      Write-Log "Ny version $nv (har '$($script:ver)'). Henter."
      New-Item -ItemType Directory -Force -Path $tmp | Out-Null
      $srvPath = Join-Path $here 'server.ps1'
      $files = @(@('infernalist-guide.html', $html, [string]$vj.html), @('local/server.ps1', $srvPath, [string]$vj.server))
      foreach ($f in $files) {
        $dl = Join-Path $tmp ([IO.Path]::GetFileName($f[0]))
        Invoke-WebRequest -UseBasicParsing -TimeoutSec 90 -Uri ($base + $f[0]) -OutFile $dl -UserAgent 'poe2-guide'
        if ((Get-FileHash -LiteralPath $dl -Algorithm SHA256).Hash -ne $f[2].ToUpper()) { throw "$($f[0]) passer ikke med version $nv" }
      }
      $oldSrv = (Get-FileHash -LiteralPath $srvPath -Algorithm SHA256).Hash
      foreach ($f in $files) { Copy-Item -LiteralPath (Join-Path $tmp ([IO.Path]::GetFileName($f[0]))) -Destination $f[1] -Force }
      [IO.File]::WriteAllText($verf, $nv)
      Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
      if ($oldSrv -ne $vj.server.ToUpper()) {
        Write-Log 'Programmet er nyt. Starter det nye.'
        $a = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$srvPath`"", '-Port', $Port, '-UpdatedFrom', "`"x$($script:ver)`"")
        if ($NoBrowser) { $a += '-NoBrowser' }
        Start-Process -FilePath (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $a -WindowStyle Hidden
        exit 0
      }
      $script:updated = $nv; $script:ver = $nv
      Write-Log "Opdateret til $nv"
    }
  } catch {
    $script:updErr = $_.Exception.Message; Write-Log "Opdatering sprunget over: $($script:updErr)"
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
  }
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class IgWin {
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
}
'@

# ---------- Find Client.txt ----------
function Find-ClientLog {
  $cfg = Join-Path $here 'logsti.txt'
  if (Test-Path -LiteralPath $cfg) {
    $p = (Get-Content -LiteralPath $cfg -Raw -Encoding UTF8).Trim()
    if ($p -and (Test-Path -LiteralPath $p)) { return $p }
  }
  $cands = New-Object System.Collections.Generic.List[string]
  foreach ($steam in @("${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam")) {
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    $cands.Add((Join-Path $steam 'steamapps\common\Path of Exile 2\logs\Client.txt'))
    if (Test-Path -LiteralPath $vdf) {
      foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) {
        $cands.Add((Join-Path ($m.Groups[1].Value -replace '\\\\', '\') 'steamapps\common\Path of Exile 2\logs\Client.txt'))
      }
    }
  }
  $cands.Add("${env:ProgramFiles(x86)}\Grinding Gear Games\Path of Exile 2\logs\Client.txt")
  $cands.Add("$env:ProgramFiles\Grinding Gear Games\Path of Exile 2\logs\Client.txt")
  foreach ($c in $cands) { if (Test-Path -LiteralPath $c) { return $c } }
  return $null
}
$logPath = Find-ClientLog
Write-Log "Logfil: $logPath"

# ---------- Log tail ----------
$lines  = New-Object System.Collections.Generic.List[string]
$script:pos = [int64]0
$script:rest = ''
$rx = [regex]'is now level|Generating level|\[SCENE\] Set Source|has been slain|Successfully allocated passive skill'
$script:hb = ''
function Update-Log {
  if (-not $logPath) { return }
  try {
    $fs = [IO.File]::Open($logPath, 'Open', 'Read', 'ReadWrite, Delete')
    try {
      if ($fs.Length -lt $script:pos) { $script:pos = 0; $script:rest = '' }
      if ($fs.Length -eq $script:pos) { return }
      [void]$fs.Seek($script:pos, 'Begin')
      $buf = New-Object byte[] ($fs.Length - $script:pos)
      $n = $fs.Read($buf, 0, $buf.Length)
      $script:pos += $n
      $text = $script:rest + [Text.Encoding]::UTF8.GetString($buf, 0, $n)
      $parts = $text -split "`r?`n"
      $script:rest = $parts[-1]
      for ($i = 0; $i -lt $parts.Length - 1; $i++) {
        $ln = $parts[$i]
        if ($rx.IsMatch($ln)) { $lines.Add($ln) }
        elseif ($ln.Length -ge 19 -and $ln.Substring(0, 16) -ne $script:hb -and $ln -match '^\d{4}/\d\d/\d\d \d\d:\d\d') { $script:hb = $ln.Substring(0, 16); $lines.Add($ln.Substring(0, 19) + ' ##T') }
      }
    } finally { $fs.Dispose() }
  } catch { Write-Log "Laesefejl: $($_.Exception.Message)" }
}
Update-Log
Write-Log "Linjer ved start: $($lines.Count)"

# ---------- Window ----------
$script:edge = $null
function Get-GuideWindow {
  foreach ($p in Get-Process -Name msedge, chrome -ErrorAction SilentlyContinue) {
    if ($p.MainWindowHandle -ne 0 -and ($p.MainWindowTitle -like 'PoE2-guide*' -or $p.MainWindowTitle -like 'Infernalist-guide*')) { return $p.MainWindowHandle }
  }
  return [IntPtr]::Zero
}
function Set-Overlay([bool]$on) {
  $h = Get-GuideWindow
  if ($h -eq [IntPtr]::Zero) { return $false }
  $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
  [void][IgWin]::ShowWindow($h, 9)
  if ($on) {
    $w = 440; $hh = [Math]::Min(720, $wa.Height - 40)
    [void][IgWin]::SetWindowPos($h, [IntPtr](-1), $wa.Right - $w - 16, $wa.Top + 16, $w, $hh, 0x0040)
  } else {
    $w = [Math]::Min(1180, $wa.Width - 80); $hh = [Math]::Min(860, $wa.Height - 80)
    [void][IgWin]::SetWindowPos($h, [IntPtr](-2), $wa.Left + [int](($wa.Width - $w) / 2), $wa.Top + [int](($wa.Height - $hh) / 2), $w, $hh, 0x0040)
  }
  return $true
}

# ---------- HTTP ----------
$listener = New-Object System.Net.HttpListener
$bound = $false
for ($try = 0; $try -lt 10 -and -not $bound; $try++) {
  try {
    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add("http://localhost:$Port/")
    $listener.Start(); $bound = $true
  } catch { $Port++ }
}
if (-not $bound) { Write-Log 'Kunne ikke aabne en port.'; exit 1 }
Write-Log "Lytter paa http://localhost:$Port/"

function Send($ctx, [string]$body, [string]$type = 'application/json; charset=utf-8', [int]$code = 200) {
  $b = [Text.Encoding]::UTF8.GetBytes($body)
  $ctx.Response.StatusCode = $code
  $ctx.Response.ContentType = $type
  $ctx.Response.Headers['Cache-Control'] = 'no-store'
  $ctx.Response.ContentLength64 = $b.Length
  $ctx.Response.OutputStream.Write($b, 0, $b.Length)
  $ctx.Response.OutputStream.Close()
}
function J($o) { ConvertTo-Json -InputObject $o -Compress -Depth 4 }
function Get-Utf8([string]$url) {
  $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 20 -Uri $url -UserAgent 'Mozilla/5.0 (PoE2 guide)'
  return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}

if (-not $NoBrowser) {
  $exe = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
           "$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe") |
         Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if ($exe) {
    $prof = Join-Path $here 'browser-profil'
    $script:edge = Start-Process -FilePath $exe -PassThru -ArgumentList @("--app=http://localhost:$Port/", "--user-data-dir=`"$prof`"", '--window-size=1180,860', '--no-first-run', '--no-default-browser-check', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows', '--autoplay-policy=no-user-gesture-required')
  } else {
    Start-Process "http://localhost:$Port/"
  }
}

$lastAlive = Get-Date
$started = Get-Date
$task = $listener.GetContextAsync()
while ($true) {
  if (-not $task.Wait(500)) {
    if (-not $NoBrowser -and $script:edge -and ((Get-Date) - $lastAlive).TotalSeconds -ge 3) {
      $lastAlive = Get-Date
      $gone = $script:edge.HasExited -and ((Get-GuideWindow) -eq [IntPtr]::Zero)
      if ($gone -and ((Get-Date) - $started).TotalSeconds -gt 20) { Write-Log 'Vinduet er lukket. Stopper.'; break }
    }
    continue
  }
  $ctx = $task.Result
  $task = $listener.GetContextAsync()
  try {
    $req = $ctx.Request
    if ($req.Url.Host -ne 'localhost' -and $req.Url.Host -ne '127.0.0.1') { Send $ctx '{}' 'application/json' 403; continue }
    switch ($req.Url.AbsolutePath) {
      '/' {
        Send $ctx ([IO.File]::ReadAllText($html, [Text.Encoding]::UTF8)) 'text/html; charset=utf-8'
      }
      '/version' {
        Send $ctx (J @{ v = $script:ver; updated = $script:updated; err = $script:updErr; dev = $script:dev })
      }
      '/lines' {
        Update-Log
        $from = 0; [void][int]::TryParse($req.QueryString['from'], [ref]$from)
        if ($from -lt 0 -or $from -gt $lines.Count) { $from = 0 }
        $arr = [string[]]@(); if ($from -lt $lines.Count) { $arr = [string[]]$lines.GetRange($from, $lines.Count - $from).ToArray() }
        Send $ctx (J @{ lines = $arr; next = $lines.Count; log = [string]$logPath })
      }
      '/clip' {
        # Windows counts every copy, also the same item twice, so compare that number instead of the text.
        $old = [string]$req.QueryString['h']
        $h = [string][IgWin]::GetClipboardSequenceNumber()
        if ($old -ne '' -and $old -eq $h) { Send $ctx (J @{ h = $h }) }
        else {
          # The game can hold the clipboard for a moment right after Ctrl+C: try a few times.
          $t = $null
          for ($i = 0; $i -lt 6 -and $null -eq $t; $i++) {
            try { $t = [string](Get-Clipboard -Raw -ErrorAction Stop); if ($null -eq $t) { $t = '' } } catch { Start-Sleep -Milliseconds 60 }
          }
          if ($null -eq $t) { Send $ctx (J @{ h = $old }) }   # not readable yet: the page asks again
          else { Send $ctx (J @{ h = $h; text = $t }) }
        }
      }
      '/top' {
        $ok = Set-Overlay ($req.QueryString['on'] -eq '1')
        Send $ctx (J @{ ok = $ok })
      }
      '/mx' {
        # Henter et build fra Maxroll: et planner-link eller en build-guide. Kun maxroll.gg.
        $u = [string]$req.QueryString['u']
        $ids = @(); $slug = ''
        if ($u -match '^https?://(www\.)?maxroll\.gg/poe2/planner/([a-z0-9]{6,12})') { $ids = @($Matches[2]) }
        elseif ($u -match '^https?://(www\.)?maxroll\.gg/poe2/build-guides/([a-z0-9\-]{3,120})') {
          $slug = $Matches[2]
          $g = Get-Utf8 "https://maxroll.gg/poe2/build-guides/$slug"
          $ids = @([regex]::Matches($g, 'data-poe2-profile="([a-z0-9]{6,12})"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        }
        elseif ($u -match '^[a-z0-9]{6,12}$') { $ids = @($u) }
        if (-not $ids.Count) { Send $ctx (J @{ error = 'Linket skal være et Maxroll PoE2-planner- eller build-guide-link.' }) 'application/json; charset=utf-8' 400; break }
        $parts = foreach ($id in ($ids | Select-Object -First 8)) {
          try { Get-Utf8 "https://planners.maxroll.gg/profiles/poe2/$id" } catch { Write-Log "Maxroll $id fejlede: $($_.Exception.Message)" }
        }
        $parts = @($parts | Where-Object { $_ -and $_.TrimStart().StartsWith('{') })
        Send $ctx ('{"slug":' + (J $slug) + ',"planners":[' + ($parts -join ',') + ']}')
      }
      default { Send $ctx '{}' 'application/json' 404 }
    }
  } catch {
    Write-Log "Fejl: $($_.Exception.Message)"
    try { Send $ctx '{}' 'application/json' 500 } catch {}
  }
}
$listener.Stop()
