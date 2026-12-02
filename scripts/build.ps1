param([ValidateSet('debug', 'release')][string]$Profile = 'debug')
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
$Target = 'x86_64-pc-windows-msvc'
$CargoArgs = @('build', '--locked', '--target', $Target, '--target-dir', "$Root/native/target")
if ($Profile -eq 'release') { $CargoArgs += '--release' }
Push-Location "$Root/native"
try {
    & cargo @CargoArgs
    if ($LASTEXITCODE -ne 0) { throw "Cargo build failed ($LASTEXITCODE)" }
} finally {
    Pop-Location
}
$Suffix = if ($Profile -eq 'debug') { '_debug' } else { '' }
Copy-Item "$Root/native/target/$Target/$Profile/endless_driving.dll" "$Root/game/native/endless_driving$Suffix.dll" -Force

# Register the extension before the first headless editor import.
$ExtensionList = "$Root/game/.godot/extension_list.cfg"
if (-not (Test-Path $ExtensionList)) {
    New-Item -ItemType Directory -Force "$Root/game/.godot" | Out-Null
    Set-Content -Path $ExtensionList -Value 'res://native/driving.gdextension' -Encoding ascii
}
