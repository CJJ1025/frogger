# Generates audio/hit.wav -- the "the frog got hit" impact sound.
#
#   pwsh -File tools/gen_hit_sound.ps1
#
# Deterministic: re-running produces byte-identical output. The sound is a short
# descending square wave with a fast decay, which reads as a cartoon "splat"
# next to the 8-bit style of the rest of the project. No external tool is used,
# so the asset can be rebuilt on any Windows machine.

$ErrorActionPreference = 'Stop'

$SampleRate = 22050
$Duration   = 0.22          # seconds
$StartHz    = 520.0
$EndHz      = 140.0
$Amplitude  = 0.55

$outDir = Join-Path $PSScriptRoot '..\audio'
$outFile = Join-Path $outDir 'hit.wav'

$count = [int]($SampleRate * $Duration)
$samples = New-Object 'int16[]' $count

$phase = 0.0
for ($i = 0; $i -lt $count; $i++) {
    $t = $i / $count                       # 0..1 through the sound
    # Frequency glides down; phase must be integrated or the pitch curve is wrong.
    $hz = $StartHz + ($EndHz - $StartHz) * $t
    $phase += 2.0 * [math]::PI * $hz / $SampleRate
    $square = if ([math]::Sin($phase) -ge 0) { 1.0 } else { -1.0 }
    # Exponential decay, plus a 4 ms attack so the first sample is not a click.
    $decay = [math]::Exp(-6.0 * $t)
    $attack = [math]::Min(1.0, ($i / $SampleRate) / 0.004)
    $v = $square * $Amplitude * $decay * $attack
    $v = [math]::Max(-1.0, [math]::Min(1.0, $v))
    $samples[$i] = [int16][math]::Round($v * 32767.0)
}

# RIFF/WAVE header for 16-bit mono PCM.
$ms = New-Object System.IO.MemoryStream
$bw = New-Object System.IO.BinaryWriter($ms)
$dataBytes = $count * 2
$bw.Write([char[]]'RIFF')
$bw.Write([int](36 + $dataBytes))
$bw.Write([char[]]'WAVE')
$bw.Write([char[]]'fmt ')
$bw.Write([int]16)               # fmt chunk size
$bw.Write([int16]1)              # PCM
$bw.Write([int16]1)              # mono
$bw.Write([int]$SampleRate)
$bw.Write([int]($SampleRate * 2))  # byte rate
$bw.Write([int16]2)              # block align
$bw.Write([int16]16)             # bits per sample
$bw.Write([char[]]'data')
$bw.Write([int]$dataBytes)
foreach ($s in $samples) { $bw.Write($s) }
$bw.Flush()
$bytes = $ms.ToArray()
$bw.Dispose()
$ms.Dispose()

if (-not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir | Out-Null
}
[System.IO.File]::WriteAllBytes($outFile, $bytes)
Write-Host ("[hit.wav] wrote {0} ({1} bytes, {2} samples, {3} Hz mono 16-bit)" -f $outFile, $bytes.Length, $count, $SampleRate)
