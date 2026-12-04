# Launches a separate, windowed Factorio instance on a fresh sandbox map:
# cheat mode, everything researched, a starter kit, and the test scenario
# already built (global roboport on the left, local roboport on the right).
# Uses test-run/ only, so it runs alongside a normal game.
#
#   .\tests\play.ps1 [-Profile base|spaceage|k2]
param(
  [ValidateSet("base", "spaceage", "k2")] [string]$Profile = "spaceage",
  [string]$Factorio = "D:\SteamLibrary\steamapps\common\Factorio\bin\x64\factorio.exe",
  [string]$UserMods = "$env:APPDATA\Factorio\mods"
)
. (Join-Path $PSScriptRoot "env.ps1")
# Without this, the Steam build relaunches itself through Steam and drops the arguments.
$env:SteamAppId = "427520"
Start-Process -FilePath $Factorio -ArgumentList @("--config", "`"$config`"", "--mod-directory", "`"$mods`"", "--load-game", "`"$save`"")
Write-Host "Factorio started on $save (log: $logFile)"
