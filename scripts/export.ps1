param([string]$Godot = 'godot')
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
$Version = & $Godot --version
if ($LASTEXITCODE -ne 0 -or $Version -notmatch '^4\.7\.2\.stable') { throw 'Install Godot 4.7.2 stable and the matching export templates.' }
if (-not (Test-Path "$Root/game/native/SDL3.dll")) { & "$PSScriptRoot/install-sdl.ps1" }
& "$PSScriptRoot/build.ps1" release
& "$PSScriptRoot/build.ps1" debug
New-Item -ItemType Directory -Force "$Root/dist" | Out-Null
& $Godot --headless --path "$Root/game" --editor --import
if ($LASTEXITCODE -ne 0) { throw "Godot import failed ($LASTEXITCODE)" }
& $Godot --headless --path "$Root/game" --export-release 'Windows x64' "$Root/dist/EndlessDriving.exe"
if ($LASTEXITCODE -ne 0) { throw "Godot export failed ($LASTEXITCODE)" }
foreach ($File in @('EndlessDriving.exe', 'EndlessDriving.pck', 'endless_driving.dll', 'SDL3.dll')) {
    if (-not (Test-Path "$Root/dist/$File")) { throw "Missing artifact $File" }
}
