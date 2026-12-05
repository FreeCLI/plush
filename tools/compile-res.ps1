# Compile the Windows icon resource. Dub runs this before the build on Windows.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
$ico = Join-Path $repo "assets\open-shell.ico"
if (-not (Test-Path -LiteralPath $ico)) {
    Write-Error "Missing assets\open-shell.ico"
    exit 1
}
$rc = Get-ChildItem "C:\Program Files (x86)\Windows Kits\10\bin" -Recurse -Filter rc.exe -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match '\\x64\\rc\.exe$' } |
    Sort-Object FullName -Descending |
    Select-Object -First 1
if (-not $rc) {
    Write-Error "rc.exe was not found in the Windows SDK."
    exit 1
}
$outDir = Join-Path $repo "source\windows"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$out = Join-Path $outDir "open-shell.res"
& $rc.FullName /nologo /fo $out (Join-Path $outDir "open-shell.rc")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& (Join-Path $PSScriptRoot "sync-fragment-icon.ps1")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
