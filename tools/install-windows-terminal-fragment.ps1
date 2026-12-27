# Install or refresh the Windows Terminal fragment for Plush Shell.
# Places plush.json and plush.ico together in
# %LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\FreeCLI\
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
& (Join-Path $PSScriptRoot "sync-fragment-icon.ps1")
if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$srcDir = Join-Path $repo "packaging\windows-terminal"
$dest = Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\Fragments\FreeCLI"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item -LiteralPath (Join-Path $srcDir "plush.json") -Destination (Join-Path $dest "plush.json") -Force
Copy-Item -LiteralPath (Join-Path $srcDir "plush.ico") -Destination (Join-Path $dest "plush.ico") -Force
Write-Host "Installed Windows Terminal fragment in $dest"
# Releases up to v0.2.1 used Fragments\OpenShellOrg\ and open-shell.*; remove them so Terminal lists one profile.
$legacy = Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\Fragments\OpenShellOrg"
if (Test-Path -LiteralPath $legacy) {
    Remove-Item -LiteralPath (Join-Path $legacy "open-shell.json") -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacy "open-shell.ico") -Force -ErrorAction SilentlyContinue
    if (-not (Get-ChildItem -LiteralPath $legacy -Force)) {
        Remove-Item -LiteralPath $legacy -Force
    }
    Write-Host "Removed the old open-shell fragment from $legacy"
}
