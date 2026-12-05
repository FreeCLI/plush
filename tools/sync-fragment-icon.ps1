# Copy assets/open-shell.ico (the source of truth) beside the Windows Terminal fragment.
# ICO sizes stop at 256; the 512 px drawing is PNG only.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
$src = Join-Path $repo "assets\open-shell.ico"
$destDir = Join-Path $repo "packaging\windows-terminal"
$dest = Join-Path $destDir "open-shell.ico"
if (-not (Test-Path -LiteralPath $src)) {
    Write-Error "Missing assets\open-shell.ico"
    exit 1
}
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
Copy-Item -LiteralPath $src -Destination $dest -Force
