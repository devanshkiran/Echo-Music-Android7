<#
.SYNOPSIS
  Idempotently applies all Android 7 (API 24/25) compatibility patches to Echo Music.
  Run after pulling/merging new commits from EchoMusicApp/Echo-Music.
#>
param(
  [string]$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
)

$ErrorActionPreference = "Stop"

# 1. Lower minSdk = 26 -> minSdk = 24 in all Gradle modules
Get-ChildItem $RepoRoot -Filter "build.gradle.kts" -Recurse | ForEach-Object {
  $content = [System.IO.File]::ReadAllText($_.FullName)
  if ($content -match "minSdk\s*=\s*26") {
    $updated = $content -replace "minSdk\s*=\s*26", "minSdk = 24"
    [System.IO.File]::WriteAllText($_.FullName, $updated)
    Write-Host "[OK] minSdk 26 -> 24 in $($_.FullName.Replace($RepoRoot + '\', ''))"
  }
}

# 2. Lower Rust NDK API level in rust/build_android.sh
$rustScript = Join-Path $RepoRoot "rust\build_android.sh"
if (Test-Path $rustScript) {
  $rc = [System.IO.File]::ReadAllText($rustScript)
  if ($rc -match "API=26") {
    [System.IO.File]::WriteAllText($rustScript, ($rc -replace "API=26", "API=24"))
    Write-Host "[OK] rust/build_android.sh API=26 -> API=24"
  }
}

# 3. Move API 26 <adaptive-icon> XMLs from mipmap-anydpi to mipmap-anydpi-v26
$srcDir = Join-Path $RepoRoot "app\src\main\res\mipmap-anydpi"
$dstDir = Join-Path $RepoRoot "app\src\main\res\mipmap-anydpi-v26"
if (Test-Path $srcDir) {
  New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
  Get-ChildItem $srcDir -Filter "*.xml" | ForEach-Object {
    $xml = [System.IO.File]::ReadAllText($_.FullName)
    if ($xml -match "<adaptive-icon") {
      Move-Item -Force $_.FullName (Join-Path $dstDir $_.Name)
      Write-Host "[OK] Moved adaptive icon $($_.Name) -> mipmap-anydpi-v26/"
    }
  }
}

# 4. Verify Kotlin API 26+ guards exist (warns if upstream rewrote a file)
$checks = @(
  @{ File = "app\src\main\kotlin\com\music\echo\App.kt"; Pattern = "SDK_INT >= Build\.VERSION_CODES\.O"; Label = "App.kt NotificationChannel guard" },
  @{ File = "app\src\main\kotlin\com\music\echo\playback\AudioExportService.kt"; Pattern = "SDK_INT >= Build\.VERSION_CODES\.O"; Label = "AudioExportService.kt NotificationChannel guard" },
  @{ File = "app\src\main\kotlin\com\music\echo\widget\MusicRecognizerWidgetService.kt"; Pattern = "SDK_INT < Build\.VERSION_CODES\.O"; Label = "MusicRecognizerWidgetService.kt NotificationChannel guard" },
  @{ File = "app\src\main\kotlin\com\music\echo\listentogether\ListenTogetherClient.kt"; Pattern = "SDK_INT < Build\.VERSION_CODES\.O"; Label = "ListenTogetherClient.kt NotificationChannel guard" },
  @{ File = "app\src\main\kotlin\com\music\echo\utils\CustomIconShortcut.kt"; Pattern = "SDK_INT < Build\.VERSION_CODES\.O"; Label = "CustomIconShortcut.kt ShortcutManager guard" },
  @{ File = "app\src\main\kotlin\com\music\echo\playback\MusicService.kt"; Pattern = "legacyAudioFocusListener"; Label = "MusicService.kt API 24-25 AudioFocus fallback" }
)

$missing = 0
foreach ($c in $checks) {
  $p = Join-Path $RepoRoot $c.File
  if ((Test-Path $p) -and (Select-String -Path $p -Pattern $c.Pattern -Quiet)) {
    Write-Host "[OK] $($c.Label)"
  } else {
    Write-Warning "[CHECK] $($c.Label) not found in $($c.File) — review manually after upstream merge!"
    $missing++
  }
}

if ($missing -gt 0) {
  Write-Warning "$missing Kotlin guard check(s) need manual review."
  exit 1
}

Write-Host "`nAll Android 7 (API 24+) compatibility checks passed!"
