# Shared setup for run.ps1 / play.ps1: isolated config, write-data and mod folder
# per profile under test-run/, then a fresh map created with the test mod.
# Dot-source it after defining $Profile, $Factorio, $UserMods.
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$run = Join-Path $root "test-run"
$data = Join-Path $run "data-$Profile"
$mods = Join-Path $run "mods-$Profile"
$config = Join-Path $run "config-$Profile.ini"
$save = Join-Path $run "test-$Profile.zip"
$logFile = Join-Path $data "factorio-current.log"
New-Item -ItemType Directory -Force $data, $mods | Out-Null
"[path]`nread-data=__PATH__executable__/../../data`nwrite-data=$($data -replace '\\','/')" | Set-Content $config

foreach ($link in @(@("local-drone-network", "local-drone-network"), @("ldn-test", "tests\ldn-test"))) {
  $path = Join-Path $mods $link[0]
  if (-not (Test-Path $path)) { New-Item -ItemType Junction -Path $path -Target (Join-Path $root $link[1]) | Out-Null }
}

$dlc = $Profile -ne "base"
$enabled = [ordered]@{ "base" = $true; "elevated-rails" = $dlc; "quality" = $dlc; "recycler" = $dlc; "space-age" = $dlc;
  "local-drone-network" = $true; "ldn-test" = $true }
if ($Profile -eq "k2") {
  foreach ($name in "flib", "Krastorio2", "Krastorio2Assets", "Krastorio2MenuSimulations") {
    $zip = Get-ChildItem $UserMods -Filter "${name}_*.zip" | Sort-Object Name | Select-Object -Last 1
    if (-not $zip) { throw "missing $name in $UserMods" }
    if (-not (Test-Path (Join-Path $mods $zip.Name))) { Copy-Item $zip.FullName $mods }
    $enabled[$name] = $true
  }
}
@{ mods = @($enabled.GetEnumerator() | ForEach-Object { @{ name = $_.Key; enabled = $_.Value } }) } |
  ConvertTo-Json -Depth 3 | Set-Content (Join-Path $mods "mod-list.json")

Remove-Item $save -ErrorAction SilentlyContinue
$common = @("--config", $config, "--mod-directory", $mods, "--disable-audio")
& $Factorio @common --create $save | Out-Null
if (-not (Test-Path $save)) { Get-Content $logFile -Tail 40; throw "map creation failed" }
