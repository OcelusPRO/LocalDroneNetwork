# Headless test: creates a fresh map with the test mod, simulates it, prints results.
# Everything runs from test-run/ (own config, write-data and mod folder per profile),
# so the normal game install and its mods are left untouched.
#
#   .\tests\run.ps1                    # base game only
#   .\tests\run.ps1 -Profile spaceage  # + Space Age, quality, elevated rails
#   .\tests\run.ps1 -Profile k2        # + Space Age + Krastorio 2 (zips copied from the user mods folder)
param(
  [ValidateSet("base", "spaceage", "k2")] [string]$Profile = "base",
  [string]$Factorio = "D:\SteamLibrary\steamapps\common\Factorio\bin\x64\factorio.exe",
  [string]$UserMods = "$env:APPDATA\Factorio\mods",
  [int]$Ticks = 3100
)
. (Join-Path $PSScriptRoot "env.ps1")
& $Factorio @common --benchmark $save --benchmark-ticks $Ticks | Out-Null
Select-String -Path $logFile -Pattern "LDN-TEST|Error" | ForEach-Object { $_.Line }
