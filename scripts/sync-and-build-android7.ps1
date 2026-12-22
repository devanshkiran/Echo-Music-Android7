<#
.SYNOPSIS
  Syncs latest features from EchoMusicApp/Echo-Music, keeps Android 7 (API 24+) patches applied,
  and builds an Android 7+ compatible APK.

.EXAMPLE
  .\scripts\sync-and-build-android7.ps1 -Variant universalFossDebug
  .\scripts\sync-and-build-android7.ps1 -Variant arm64FossDebug -SkipPull
#>
param(
  [ValidateSet("universalFossDebug", "arm64FossDebug", "armeabiFossDebug", "universalGmsDebug", "universalFossRelease")]
  [string]$Variant = "universalFossDebug",
  [string]$JavaHome = "C:\Android\jdk-21",
  [string]$AndroidHome = "C:\Android\Sdk",
  [switch]$SkipPull
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Push-Location $RepoRoot

try {
  if (-not $SkipPull) {
    Write-Host "=== Fetching latest upstream commits from EchoMusicApp/Echo-Music ==="
    git fetch origin main --tags
    git merge --no-edit origin/main
  }

  Write-Host "=== Applying / verifying Android 7 (API 24+) compatibility patches ==="
  & (Join-Path $PSScriptRoot "apply-android7-compat.ps1") -RepoRoot $RepoRoot

  $env:JAVA_HOME = $JavaHome
  $env:ANDROID_HOME = $AndroidHome
  $env:ANDROID_SDK_ROOT = $AndroidHome
  $env:PATH = "$JavaHome\bin;$AndroidHome\platform-tools;$env:PATH"

  $task = "assemble" + $Variant.Substring(0, 1).ToUpper() + $Variant.Substring(1)
  Write-Host "=== Building APK: gradlew.bat $task ==="
  & .\gradlew.bat $task --no-daemon --stacktrace

  Write-Host "`n=== Build complete! Output APKs: ==="
  Get-ChildItem (Join-Path $RepoRoot "app\build\outputs\apk") -Filter "*.apk" -Recurse |
    Select-Object FullName, @{N="SizeMB";E={[math]::Round($_.Length/1MB,2)}}, LastWriteTime |
    Format-Table -AutoSize
} finally {
  Pop-Location
}
