# Places the city-block buildings and street props that populate
# scenes/game.tscn, each with its own collision.
#
#   pwsh -File tools/place_buildings.ps1
#
# The script is idempotent: every node it generates is named Bld_* / Prop_* and
# every resource id it generates starts with "bld_" or "RectangleShape2D_bld_",
# so a re-run strips the previous output before writing the new one. Hand-edited
# nodes in the scene are never touched.
#
# Two conventions matter for gameplay:
#   * Collision covers only the BASE strip of each building (the bottom few
#     pixels), not the whole sprite. That is what lets the frog walk "behind" a
#     house instead of bumping into empty pixels above the roof line.
#   * Bodies use collision_layer 8 (the project's "walls" layer, layer 4), which
#     the player's collision_mask 9 already includes, and collision_mask 0 so
#     they never detect anything themselves.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$Project = 'C:/Users/Jiaji/Documents/frogger'
$Scene   = Join-Path $Project 'scenes/game.tscn'

# X/Y are the node (sprite centre) positions in world space. FootW/FootH is the
# collision footprint, measured in pixels from the base of the sprite.
$items = @(
    # --- top grass: a decorative skyline, entirely above the win boundary ---
    # Bases sit on the grass/pavement line (y = -192) so the facades are actually
    # visible from the pavement. The frog wins at about y = -158, so it never
    # needs to walk up to these collision strips.
    @{ Name = 'Bld_house2_a'; Tex = 'house2.png'; X = -140; Y = -248; FootW = 74; FootH = 22 },
    @{ Name = 'Bld_house1_a'; Tex = 'house1.png'; X =  -52; Y = -232; FootW = 88; FootH = 20 },
    @{ Name = 'Bld_house3_a'; Tex = 'house3.png'; X =   26; Y = -224; FootW = 44; FootH = 16 },
    @{ Name = 'Bld_house1_b'; Tex = 'house1.png'; X =  104; Y = -232; FootW = 88; FootH = 20 },
    # --- bottom grass: two buildings framing the start area ---
    @{ Name = 'Bld_house3_c'; Tex = 'house3.png'; X = -168; Y =  288; FootW = 44; FootH = 16 },
    @{ Name = 'Bld_house1_c'; Tex = 'house1.png'; X =  140; Y =  280; FootW = 88; FootH = 20 },
    # --- street props on the pavements ---
    @{ Name = 'Prop_bench_a';   Tex = 'bench.png';   X =   76; Y =  192; FootW =  9; FootH =  6 },
    @{ Name = 'Prop_bin_a';     Tex = 'bin.png';     X =  -74; Y =  194; FootW =  8; FootH =  5 },
    @{ Name = 'Prop_barrier_a'; Tex = 'barrier.png'; X = -152; Y =  188; FootW = 16; FootH =  8 },
    @{ Name = 'Prop_barrier_b'; Tex = 'barrier.png'; X =   14; Y =  188; FootW = 16; FootH =  8 },
    @{ Name = 'Prop_sign_a';    Tex = 'sign.png';    X = -180; Y = -166; FootW = 13; FootH =  6 },
    @{ Name = 'Prop_traffic_a'; Tex = 'traffic.png'; X =  174; Y = -168; FootW = 13; FootH =  6 }
)

# ---------------------------------------------------------------------------
# Read sprite sizes
# ---------------------------------------------------------------------------
$sizeCache = @{}
foreach ($it in $items) {
    if (-not $sizeCache.ContainsKey($it.Tex)) {
        $path = Join-Path (Join-Path $Project 'graphics/objects') $it.Tex
        if (-not (Test-Path -LiteralPath $path)) { throw "missing texture: $path" }
        $img = [System.Drawing.Image]::FromFile($path)
        $sizeCache[$it.Tex] = @{ W = $img.Width; H = $img.Height }
        $img.Dispose()
    }
}

# ---------------------------------------------------------------------------
# Split the scene into blocks so generated output can be replaced cleanly
# ---------------------------------------------------------------------------
$text = (Get-Content -LiteralPath $Scene -Raw) -replace "`r`n", "`n"
$lines = $text -split "`n"

$blocks = New-Object System.Collections.Generic.List[string]
$cur = New-Object System.Collections.Generic.List[string]
foreach ($line in $lines) {
    if ($line.StartsWith('[') -and $cur.Count -gt 0) {
        $blocks.Add(($cur -join "`n"))
        $cur.Clear()
    }
    $cur.Add($line)
}
if ($cur.Count -gt 0) { $blocks.Add(($cur -join "`n")) }

$generatedNodeRe = '^\[node name="(Bld_|Prop_)[^"]*" type="StaticBody2D" parent="Objects/stuff"'
$generatedChildRe = '^\[node name="(Sprite2D|CollisionShape2D)" type="(Sprite2D|CollisionShape2D)" parent="Objects/stuff/(Bld_|Prop_)[^"]*"'
$generatedExtRe = '^\[ext_resource .* id="bld_'
$generatedSubRe = '^\[sub_resource type="RectangleShape2D" id="bld_'

$kept = New-Object System.Collections.Generic.List[string]
$removed = 0
foreach ($b in $blocks) {
    $head = ($b -split "`n")[0]
    if ($head -match $generatedNodeRe -or $head -match $generatedChildRe -or
        $head -match $generatedExtRe  -or $head -match $generatedSubRe) {
        $removed++
        continue
    }
    $kept.Add($b)
}

# path -> existing ext_resource id, so a texture that is already referenced is
# reused instead of being declared twice.
$extIdByPath = @{}
foreach ($b in $kept) {
    $head = ($b -split "`n")[0]
    if ($head -match '^\[ext_resource') {
        $m = [regex]::Match($head, 'path="([^"]+)".*id="([^"]+)"')
        if (-not $m.Success) { $m = [regex]::Match($head, 'id="([^"]+)".*path="([^"]+)"') }
        if ($m.Success) {
            if ($m.Groups[1].Value.StartsWith('res://')) {
                $extIdByPath[$m.Groups[1].Value] = $m.Groups[2].Value
            } else {
                $extIdByPath[$m.Groups[2].Value] = $m.Groups[1].Value
            }
        }
    }
}

# ---------------------------------------------------------------------------
# Build the new blocks
# ---------------------------------------------------------------------------
$newExt  = New-Object System.Collections.Generic.List[string]
$newSub  = New-Object System.Collections.Generic.List[string]
$newNode = New-Object System.Collections.Generic.List[string]

foreach ($it in $items) {
    $resPath = 'res://graphics/objects/' + $it.Tex
    $slug = ($it.Tex -replace '\.png$', '') -replace '[^A-Za-z0-9]', '_'

    if (-not $extIdByPath.ContainsKey($resPath)) {
        $id = 'bld_' + $slug
        $extIdByPath[$resPath] = $id
        $newExt.Add(("[ext_resource type=`"Texture2D`" path=`"$resPath`" id=`"$id`"]"))
    }
    $texId = $extIdByPath[$resPath]

    $tex = $sizeCache[$it.Tex]
    # Sprite2D is centred on the node, so the base strip sits this far below it.
    $footY = [math]::Round(($tex.H / 2.0) - ($it.FootH / 2.0), 1)

    $shapeId = 'bld_' + $it.Name.Replace('Bld_', '').Replace('Prop_', '')
    $newSub.Add(("[sub_resource type=`"RectangleShape2D`" id=`"$shapeId`"]`nsize = Vector2($($it.FootW), $($it.FootH))"))

    $newNode.Add(@"
[node name="$($it.Name)" type="StaticBody2D" parent="Objects/stuff"]
position = Vector2($($it.X), $($it.Y))
collision_layer = 8
collision_mask = 0
metadata/_edit_group_ = true

[node name="Sprite2D" type="Sprite2D" parent="Objects/stuff/$($it.Name)"]
texture = ExtResource("$texId")

[node name="CollisionShape2D" type="CollisionShape2D" parent="Objects/stuff/$($it.Name)"]
position = Vector2(0, $footY)
shape = SubResource("$shapeId")
"@)
}

# ---------------------------------------------------------------------------
# Splice: ext_resources after the last ext_resource, sub_resources after the
# last sub_resource, nodes just before the first [connection.
# ---------------------------------------------------------------------------
$lastExt = -1; $lastSub = -1; $firstConn = -1
for ($i = 0; $i -lt $kept.Count; $i++) {
    $head = ($kept[$i] -split "`n")[0]
    if ($head -match '^\[ext_resource') { $lastExt = $i }
    if ($head -match '^\[sub_resource') { $lastSub = $i }
    if ($head -match '^\[connection' -and $firstConn -lt 0) { $firstConn = $i }
}
if ($firstConn -lt 0) { $firstConn = $kept.Count }

$out = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $kept.Count; $i++) {
    $out.Add($kept[$i])
    if ($i -eq $lastExt) { foreach ($e in $newExt) { $out.Add($e) } }
    if ($i -eq $lastSub) { foreach ($s in $newSub) { $out.Add($s) } }
    if ($i -eq ($firstConn - 1)) { foreach ($n in $newNode) { $out.Add($n) } }
}
if ($firstConn -eq $kept.Count) {
    foreach ($n in $newNode) { $out.Add($n) }
}

$result = ($out -join "`n`n") + "`n"
Set-Content -LiteralPath $Scene -Value $result -NoNewline

Write-Host ("[buildings] replaced {0} old generated block(s); wrote {1} node(s), {2} new ext_resource(s), {3} shape(s)" -f $removed, $newNode.Count, $newExt.Count, $newSub.Count)
foreach ($it in $items) {
    $tex = $sizeCache[$it.Tex]
    Write-Host ("  {0,-16} {1,-12} at ({2},{3})  sprite {4}x{5}  foot {6}x{7}" -f $it.Name, $it.Tex, $it.X, $it.Y, $tex.W, $tex.H, $it.FootW, $it.FootH)
}
