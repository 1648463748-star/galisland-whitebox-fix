@echo off
setlocal
set "GAL_FIX_BAT_DIR=%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $marker='### POWERSHELL ###'; $raw=[System.IO.File]::ReadAllText('%~f0'); $idx=$raw.LastIndexOf($marker); if($idx -lt 0){ throw 'Internal marker not found.' }; $code=$raw.Substring($idx + $marker.Length); & ([ScriptBlock]::Create($code)) @args" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Failed. If the app is under Program Files, run this bat as administrator.
  pause
)
exit /b %RC%

### POWERSHELL ###
param(
  [string]$Arg1,
  [string]$Arg2
)

$ErrorActionPreference = 'Stop'

function Write-Info {
  param([string]$Message)
  Write-Host "[GalFix] $Message"
}

function Normalize-AppDir {
  param([string]$Path)

  if ([string]::IsNullOrWhiteSpace($Path)) {
    return $null
  }

  $expanded = [Environment]::ExpandEnvironmentVariables($Path.Trim('"'))
  if ([string]::IsNullOrWhiteSpace($expanded)) {
    return $null
  }

  if (Test-Path -LiteralPath $expanded -PathType Leaf) {
    $expanded = Split-Path -Parent $expanded
  }

  if ((Split-Path -Leaf $expanded) -ieq 'resources') {
    $expanded = Split-Path -Parent $expanded
  }

  return $expanded
}

function Find-Bytes {
  param(
    [byte[]]$Bytes,
    [byte[]]$Pattern
  )

  $matches = New-Object System.Collections.Generic.List[int]
  $start = 0
  while ($start -lt $Bytes.Length) {
    $idx = [Array]::IndexOf($Bytes, $Pattern[0], $start)
    if ($idx -lt 0) {
      break
    }

    $ok = $idx + $Pattern.Length -le $Bytes.Length
    if ($ok) {
      for ($i = 1; $i -lt $Pattern.Length; $i++) {
        if ($Bytes[$idx + $i] -ne $Pattern[$i]) {
          $ok = $false
          break
        }
      }
    }

    if ($ok) {
      $matches.Add($idx)
      $start = $idx + $Pattern.Length
    } else {
      $start = $idx + 1
    }
  }

  return $matches
}

function Stop-TargetApp {
  param([string]$ExePath)

  $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
    try { $_.Path -eq $ExePath } catch { $false }
  }

  foreach ($proc in $procs) {
    try {
      if ($proc.MainWindowHandle -ne 0) {
        [void]$proc.CloseMainWindow()
      }
    } catch {}
  }

  if (@($procs).Count -gt 0) {
    Start-Sleep -Seconds 3
  }

  $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
    try { $_.Path -eq $ExePath } catch { $false }
  }

  foreach ($proc in $procs) {
    try { Stop-Process -Id $proc.Id -Force } catch {}
  }
}

$mode = 'patch'
$target = $Arg1

if ($Arg1 -match '^(?i)(/|-)?restore$') {
  $mode = 'restore'
  $target = $Arg2
} elseif ($Arg1 -match '^(?i)(/|-)?patch$') {
  $mode = 'patch'
  $target = $Arg2
}

$candidates = New-Object System.Collections.Generic.List[string]
foreach ($candidate in @($target, (Get-Location).Path, $env:GAL_FIX_BAT_DIR, 'I:\Galisland', 'D:\Galisland', 'C:\Galisland')) {
  $normalized = Normalize-AppDir $candidate
  if ($null -ne $normalized -and -not $candidates.Contains($normalized)) {
    $candidates.Add($normalized)
  }
}

$appDir = $null
foreach ($candidate in $candidates) {
  if (Test-Path -LiteralPath (Join-Path $candidate 'resources\app.asar')) {
    $appDir = $candidate
    break
  }
}

if ($null -eq $appDir) {
  throw 'Could not find resources\app.asar. Run this bat from the Galisland folder, or pass the Galisland folder path as an argument.'
}

$exe = Join-Path $appDir 'Galisland.exe'
$asar = Join-Path $appDir 'resources\app.asar'
$backup = Join-Path $appDir 'resources\app.asar.bak-whitebox-original'
$legacyBackup = Join-Path $appDir 'resources\app.asar.bak-whitebox-20260704'

Write-Info "Target: $appDir"
Stop-TargetApp -ExePath $exe

if ($mode -eq 'restore') {
  if (-not (Test-Path -LiteralPath $backup) -and (Test-Path -LiteralPath $legacyBackup)) {
    $backup = $legacyBackup
  }
  if (-not (Test-Path -LiteralPath $backup)) {
    throw "Backup not found: $backup"
  }
  Copy-Item -LiteralPath $backup -Destination $asar -Force
  Write-Info "Restored from: $backup"
  Write-Info 'Done.'
  exit 0
}

$bytes = [System.IO.File]::ReadAllBytes($asar)
$enc = [System.Text.Encoding]::ASCII
$from = $enc.GetBytes('  initPuppeteer();')
$to = $enc.GetBytes('  /*no autostart*/')

if ($from.Length -ne $to.Length) {
  throw 'Internal replacement length mismatch.'
}

$fromMatches = Find-Bytes -Bytes $bytes -Pattern $from
$toMatches = Find-Bytes -Bytes $bytes -Pattern $to

if ($fromMatches.Count -eq 0 -and $toMatches.Count -gt 0) {
  Write-Info 'Already patched. Nothing to do.'
  exit 0
}

if ($fromMatches.Count -ne 1) {
  throw "Expected exactly one initPuppeteer startup call, found $($fromMatches.Count). This app version may be different."
}

if (-not (Test-Path -LiteralPath $backup)) {
  Copy-Item -LiteralPath $asar -Destination $backup
  Write-Info "Backup created: $backup"
} else {
  Write-Info "Backup already exists: $backup"
}

[Array]::Copy($to, 0, $bytes, $fromMatches[0], $to.Length)
[System.IO.File]::WriteAllBytes($asar, $bytes)

Write-Info 'Patched startup Puppeteer autostart.'
Write-Info 'Done. Start Galisland again and the about:blank white box should be gone.'
