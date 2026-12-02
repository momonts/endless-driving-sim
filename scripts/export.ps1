param([string]$Godot = 'godot', [string]$OutputDirectory = '')
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
$Version = & $Godot --version
if ($LASTEXITCODE -ne 0 -or $Version -notmatch '^4\.7\.2\.stable') { throw 'Install Godot 4.7.2 stable and the matching export templates.' }
if (-not (Test-Path "$Root/game/native/SDL3.dll")) { & "$PSScriptRoot/install-sdl.ps1" }
& "$PSScriptRoot/build.ps1" release
& "$PSScriptRoot/build.ps1" debug
if (-not $OutputDirectory) { $OutputDirectory = "$Root/dist" }
$OutputDirectory = (New-Item -ItemType Directory -Force $OutputDirectory).FullName

function Invoke-ExportStep([string]$Step, [string[]]$Arguments) {
    $Log = & $Godot --headless --path "$Root/game" @Arguments 2>&1
    $Code = $LASTEXITCODE
    $Log | ForEach-Object { Write-Host $_ }
    if ($Code -ne 0 -or ($Log | Select-String 'SCRIPT ERROR:|^ERROR:|^USER ERROR:')) {
        throw "Godot $Step failed ($Code)"
    }
}

Invoke-ExportStep -Step import -Arguments @('--editor', '--import')
Invoke-ExportStep -Step export -Arguments @('--export-release', 'Windows x64', (Join-Path $OutputDirectory 'EndlessDriving.exe'))
foreach ($File in @('EndlessDriving.exe', 'EndlessDriving.pck', 'endless_driving.dll', 'SDL3.dll')) {
    $Artifact = Get-Item -LiteralPath (Join-Path $OutputDirectory $File)
    if ($Artifact.Length -eq 0) { throw "Empty artifact $File" }
}
