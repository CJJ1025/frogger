#!/usr/bin/env pwsh
# Regenerates fonts/frogger_ui_cjk.otf -- the bundled CJK fallback font.
#
#   pwsh -File tools/subset_ui_font.ps1
#
# Why this exists: the pixel fonts (Better VCR, Crackman) have no Chinese glyphs.
# On desktop Godot falls back to a system font, but the HTML5 export has no system
# font access, so Chinese text became tofu boxes in the browser. The fix is to
# bundle a font that covers exactly the characters the UI uses: Noto Sans SC is
# 8.3 MB, the subset is ~16 KB.
#
# Re-run this after adding or changing any Chinese string. Scenes/ui/ui_font.gd
# installs the result as a fallback of both pixel fonts at runtime.
#
# Source font: Noto Sans SC, SIL Open Font License 1.1 (fonts/NOTO_LICENSE.txt).
# Requires: python + fonttools (pip install fonttools).

$ErrorActionPreference = 'Stop'

$Project = Split-Path -Parent $PSScriptRoot
$Python  = 'C:\Users\Jiaji\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe'
$SourceUrl = 'https://cdn.jsdelivr.net/gh/notofonts/noto-cjk@main/Sans/SubsetOTF/SC/NotoSansSC-Regular.otf'
$Work    = Join-Path $env:TEMP 'frogger-font'
$Source  = Join-Path $Work 'NotoSansSC-Regular.otf'
$Chars   = Join-Path $Work 'chars_all.txt'
$Out     = Join-Path $Project 'fonts\frogger_ui_cjk.otf'

New-Item -ItemType Directory -Force -Path $Work | Out-Null

if (-not (Test-Path -LiteralPath $Source)) {
    Write-Host "[font] downloading Noto Sans SC"
    Invoke-WebRequest -Uri $SourceUrl -OutFile $Source -UseBasicParsing -TimeoutSec 300
}
Write-Host ("[font] source {0:N0} bytes" -f (Get-Item $Source).Length)

# 1. every CJK character that appears in the project's scenes, scripts and config
$files = Get-ChildItem $Project -Recurse -File -Include *.tscn, *.gd, *.godot, *.cfg |
         Where-Object { $_.FullName -notmatch '\\\.godot\\' -and $_.FullName -notmatch '\\addons\\' }
$chars = New-Object System.Collections.Generic.HashSet[string]
foreach ($f in $files) {
    $txt = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8
    foreach ($m in [regex]::Matches($txt, '[\u3000-\u303F\u4E00-\u9FFF\uFF00-\uFFEF]')) { [void]$chars.Add($m.Value) }
}
Write-Host ("[font] {0} distinct CJK characters in use" -f $chars.Count)

# 2. printable ASCII as well: the subset also serves mixed strings such as
#    "WASD / 方向键移动  空格 开始  Esc 暂停" when it is used directly.
$ascii = -join (32..126 | ForEach-Object { [char]$_ })
Set-Content -LiteralPath $Chars -Value ($ascii + (($chars | Sort-Object) -join '')) -NoNewline -Encoding utf8

# 3. subset (no hinting, no OpenType layout: the UI needs none of it)
& $Python -m fontTools.subset $Source --text-file="$Chars" --output-file="$Out" `
    --no-hinting --desubroutinize --drop-tables+=DSIG,GSUB,GPOS,GDEF
if (-not (Test-Path -LiteralPath $Out)) { throw "subset failed: $Out not written" }

Write-Host ("[font] wrote {0} ({1:N0} bytes)" -f $Out, (Get-Item $Out).Length)
Write-Host '[font] reopen the project in the editor so Godot re-imports the font'
