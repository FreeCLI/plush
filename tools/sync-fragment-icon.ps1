# Copy assets/plush.ico (the source of truth) beside the Windows Terminal fragment.
# ICO sizes stop at 256; the 512 px drawing is PNG only.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
$src = Join-Path $repo "assets\plush.ico"
$destDir = Join-Path $repo "packaging\windows-terminal"
$dest = Join-Path $destDir "plush.ico"
if (-not (Test-Path -LiteralPath $src)) {
    Write-Error "Missing assets\plush.ico"
    exit 1
}
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
Copy-Item -LiteralPath $src -Destination $dest -Force
