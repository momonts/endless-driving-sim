param([string]$Godot = 'godot')
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
& "$PSScriptRoot/build.ps1" debug
Push-Location "$Root/native"
try {
    & cargo test --locked
    if ($LASTEXITCODE -ne 0) { throw "Rust tests failed ($LASTEXITCODE)" }
} finally {
    Pop-Location
}

function Invoke-Headless([string[]]$Arguments) {
    $Log = & $Godot --headless --path "$Root/game" @Arguments 2>&1
    $Code = $LASTEXITCODE
    $Log | ForEach-Object { Write-Host $_ }
    if ($Code -ne 0 -or ($Log | Select-String 'SCRIPT ERROR:|^ERROR:|^USER ERROR:')) {
        throw "Godot check failed ($Code)"
    }
}
Invoke-Headless -Arguments @('--editor', '--import')
Get-ChildItem "$Root/game/tests" -Filter '*.gd' | ForEach-Object {
    Invoke-Headless -Arguments @('--fixed-fps', '120', '--script', "res://tests/$($_.Name)")
}
