param([string]$LicenseDestination = '')
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
$Version = '3.4.22'
$Hash = '274a51d063f1e66dc4a529af80e52e5f9de382be3f045b84f0560d76b277f417'
$Work = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
New-Item -ItemType Directory $Work | Out-Null
try {
    $Archive = "$Work/SDL3.zip"
    Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/libsdl-org/SDL/releases/download/release-$Version/SDL3-$Version-win32-x64.zip" -OutFile $Archive
    if ((Get-FileHash -Algorithm SHA256 $Archive).Hash -ne $Hash) { throw "SDL3 archive checksum mismatch" }
    Expand-Archive $Archive -DestinationPath "$Work/sdl"
    Copy-Item "$Work/sdl/SDL3.dll" "$Root/game/native/SDL3.dll" -Force
    if ($LicenseDestination) { Copy-Item "$Work/sdl/LICENSE.txt" $LicenseDestination -Force }
} finally {
    Remove-Item -Recurse -Force $Work
}
