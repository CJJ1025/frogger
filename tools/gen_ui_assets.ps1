# Regenerates the pixel-art UI sprites used by the HUD.
#
# The art is defined as plain character patterns so it stays reviewable and
# reproducible: rerunning this script produces byte-identical PNGs. Godot
# imports them on the next editor scan.
#
# Run:  pwsh -File tools/gen_ui_assets.ps1

Add-Type -AssemblyName System.Drawing

$outDir = Join-Path $PSScriptRoot '..\graphics\ui'
$outDir = [System.IO.Path]::GetFullPath($outDir)
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

function ConvertTo-Color([string]$hex) {
    return [System.Drawing.ColorTranslator]::FromHtml($hex)
}

# Draws a sprite from '#'/'.' rows. '#' becomes art, '.' becomes transparent.
# Pixels whose 4-neighbourhood touches '.' (or the edge) become the outline
# colour, so every shape gets a crisp 1px silhouette for free.
function New-PixelSprite {
    param(
        [string[]]$Pattern,
        [string]$Name,
        [string]$Fill = '#E8556B',
        [string]$Outline = '#8E2C42',
        [string]$Highlight = '',
        [int[][]]$HighlightPixels = @()
    )

    $h = $Pattern.Count
    $w = $Pattern[0].Length

    for ($y = 0; $y -lt $h; $y++) {
        if ($Pattern[$y].Length -ne $w) {
            throw "pattern row $y has length $($Pattern[$y].Length), expected $w"
        }
    }

    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $fillColor = ConvertTo-Color $Fill
    $outlineColor = ConvertTo-Color $Outline
    $neighbours = @(@(1, 0), @(-1, 0), @(0, 1), @(0, -1))

    for ($y = 0; $y -lt $h; $y++) {
        for ($x = 0; $x -lt $w; $x++) {
            if ($Pattern[$y][$x] -ne '#') {
                $bmp.SetPixel($x, $y, [System.Drawing.Color]::Transparent)
                continue
            }
            $isEdge = $false
            foreach ($d in $neighbours) {
                $nx = $x + $d[0]
                $ny = $y + $d[1]
                if ($nx -lt 0 -or $ny -lt 0 -or $nx -ge $w -or $ny -ge $h) {
                    $isEdge = $true
                    break
                }
                if ($Pattern[$ny][$nx] -ne '#') {
                    $isEdge = $true
                    break
                }
            }
            $color = if ($isEdge) { $outlineColor } else { $fillColor }
            $bmp.SetPixel($x, $y, $color)
        }
    }

    if ($Highlight -ne '') {
        $hl = ConvertTo-Color $Highlight
        foreach ($p in $HighlightPixels) {
            $bmp.SetPixel($p[0], $p[1], $hl)
        }
    }

    $path = Join-Path $outDir "$Name.png"
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return [pscustomobject]@{ Name = "$Name.png"; Width = $w; Height = $h; Path = $path }
}

# 16x16 heart: 1px of transparent padding top and bottom so the shape reads as
# vertically centred when a TextureRect keeps its native size.
$heart = @(
    '................',
    '...##......##...',
    '..####....####..',
    '.######..######.',
    '.##############.',
    '.##############.',
    '.##############.',
    '.##############.',
    '..############..',
    '..############..',
    '...##########...',
    '....########....',
    '.....######.....',
    '......####......',
    '.......##.......',
    '................'
)

# Top-left interior pixels catch the light, which is what sells "glossy pixel
# art" versus a flat silhouette.
$heartHighlight = @(@(4, 3), @(5, 3), @(4, 4))

$results = @()
$results += New-PixelSprite -Pattern $heart -Name 'heart_full' `
    -Fill '#E8556B' -Outline '#8E2C42' -Highlight '#FF9DAE' -HighlightPixels $heartHighlight

$results += New-PixelSprite -Pattern $heart -Name 'heart_empty' `
    -Fill '#4A3B57' -Outline '#2E2438'

# --- fullscreen toggle ------------------------------------------------------
# Four L-shaped brackets opening outward, the conventional "expand" symbol.
# The same sprite is reused after entering fullscreen; the button only toggles.

$expand = @(
    '................',
    '.####......####.',
    '.#............#.',
    '.#............#.',
    '................',
    '................',
    '................',
    '................',
    '................',
    '................',
    '................',
    '.#............#.',
    '.#............#.',
    '.####......####.',
    '................',
    '................'
)

# The bracket is one pixel thick, so the auto-outline pass would recolour every
# pixel of it with the outline colour -- a dark glyph on a dark panel, which is
# invisible. Drawing fill and outline in the same light colour keeps the symbol
# legible; the panel behind it supplies the contrast.
$results += New-PixelSprite -Pattern $expand -Name 'icon_expand' `
    -Fill '#EAFBF6' -Outline '#EAFBF6'

$results | ForEach-Object {
    "{0,-18} {1,3}x{2,-3} {3}" -f $_.Name, $_.Width, $_.Height, $_.Path
}
