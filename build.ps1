# Packages the mod as dist/<name>_<version>.zip, ready for the mod portal or the mods folder.
#
#   .\build.ps1             # build into dist/
#   .\build.ps1 -Install    # also copy the zip into the Factorio mods folder
param(
  [switch]$Install,
  [string]$ModsDir = "$env:APPDATA\Factorio\mods"
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$root = $PSScriptRoot
$source = Join-Path $root "local-drone-network"
$info = Get-Content (Join-Path $source "info.json") -Raw | ConvertFrom-Json
$folder = "$($info.name)_$($info.version)"
$dist = Join-Path $root "dist"
$zipPath = Join-Path $dist "$folder.zip"

New-Item -ItemType Directory -Force $dist | Out-Null
if (Test-Path $zipPath) { Remove-Item $zipPath }

# Factorio expects a single top-level folder and forward slashes in entry names.
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
  Get-ChildItem $source -Recurse -File | ForEach-Object {
    $relative = $_.FullName.Substring($source.Length + 1) -replace '\\', '/'
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
      $zip, $_.FullName, "$folder/$relative", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
  }
} finally {
  $zip.Dispose()
}
Write-Host "Built $zipPath"

if ($Install) {
  Get-ChildItem $ModsDir -Filter "$($info.name)_*.zip" | Where-Object Name -ne "$folder.zip" | ForEach-Object {
    Write-Host "Note: older version left in place: $($_.Name)"
  }
  Copy-Item $zipPath $ModsDir -Force
  Write-Host "Installed to $ModsDir"
}
