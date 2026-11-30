#!/usr/bin/env pwsh
# Builds the Web export into release/web/ ready to upload to a static host.
#
#   pwsh -File tools/export_web.ps1
#
# The result is plain static files -- no backend, no build step on the server.
# See DEPLOY.md for what the host must send.

$ErrorActionPreference = 'Stop'

$Project = Split-Path -Parent $PSScriptRoot
$Godot   = 'D:/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe'
$OutDir  = Join-Path $Project 'release\web'
$Index   = Join-Path $OutDir 'index.html'

if (-not (Test-Path -LiteralPath $Godot)) { throw "godot not found: $Godot" }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# Stale artifacts from a previous export would be uploaded alongside the new
# ones; index.html references the files by fixed name, but leftover .pck/.wasm
# from another build only waste space and confuse CDN caches.
Get-ChildItem $OutDir -File | Remove-Item -Force

Write-Host "[web] exporting to $OutDir"
& $Godot --headless --path $Project --export-release 'Web' $Index
if ($LASTEXITCODE -ne 0) { throw "export failed with exit code $LASTEXITCODE" }
if (-not (Test-Path -LiteralPath $Index)) { throw "export produced no index.html" }

$files = Get-ChildItem $OutDir -File
$total = ($files | Measure-Object Length -Sum).Sum
Write-Host ''
Write-Host ("[web] {0} files, {1:N1} MB on disk" -f $files.Count, ($total / 1MB))
$files | Sort-Object Name | ForEach-Object {
    Write-Host ('  {0,-34} {1,8:N2} MB' -f $_.Name, ($_.Length / 1MB))
}
Write-Host ''
Write-Host '[web] upload the whole release/web/ directory; index.html is the entry point'
