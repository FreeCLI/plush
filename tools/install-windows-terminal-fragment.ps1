# Install or refresh the Windows Terminal fragment for Open Shell.
# Places open-shell.json and open-shell.ico together in
# %LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\OpenShellOrg\
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
& (Join-Path $PSScriptRoot "sync-fragment-icon.ps1")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$srcDir = Join-Path $repo "packaging\windows-terminal"
$dest = Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\Fragments\OpenShellOrg"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item -LiteralPath (Join-Path $srcDir "open-shell.json") -Destination (Join-Path $dest "open-shell.json") -Force
Copy-Item -LiteralPath (Join-Path $srcDir "open-shell.ico") -Destination (Join-Path $dest "open-shell.ico") -Force
Write-Host "Installed Windows Terminal fragment in $dest"
