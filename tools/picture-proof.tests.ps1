# Synthetic tests for picture-proof.ps1.  Run from Windows PowerShell:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\picture-proof.tests.ps1
# Exit 0 means every case passed. These do not replace the real A/B in issue #22.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$script = Join-Path $root 'picture-proof.ps1'
$work = Join-Path ([IO.Path]::GetTempPath()) ('picture-proof-tests-' + [guid]::NewGuid().ToString('N'))
$failed = $false

function New-Shot([string]$path, [int]$width, [int]$height, [Drawing.Color]$colour) {
    $bmp = New-Object System.Drawing.Bitmap($width, $height)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear($colour)
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

function Set-Region([string]$path, [int]$x, [int]$y, [int]$w, [int]$h, [Drawing.Color]$colour) {
    $src = [System.Drawing.Bitmap]::FromFile($path)
    $bmp = New-Object System.Drawing.Bitmap($src.Width, $src.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.DrawImageUnscaled($src, 0, 0)
    $brush = New-Object System.Drawing.SolidBrush($colour)
    $g.FillRectangle($brush, $x, $y, $w, $h)
    $brush.Dispose()
    $g.Dispose()
    $src.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

function Invoke-Proof([string]$a, [string]$b, [double]$tolerance, [string]$out, [int]$expected) {
    $text = (& "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $script `
        -A $a -B $b -Tolerance $tolerance -OutDir $out 2>&1 | Out-String)
    $code = $LASTEXITCODE
    Write-Host $text.Trim()
    if ($code -ne $expected) {
        throw "expected exit $expected, got $code"
    }
    return $text
}

try {
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $a = Join-Path $work 'a'
    $b = Join-Path $work 'b'
    $out = Join-Path $work 'out'
    New-Item -ItemType Directory -Force -Path $a, $b, $out | Out-Null

    # 1. Identical frames: zero over, exit 0, diff image written.
    New-Shot (Join-Path $a 'shot-1.png') 120 80 ([Drawing.Color]::FromArgb(32, 32, 32))
    Copy-Item (Join-Path $a 'shot-1.png') (Join-Path $b 'shot-1.png')
    $text = Invoke-Proof $a $b 2 $out 0
    if ($text -notmatch 'tiles_over=0/24') { throw 'identical frames: expected tiles_over=0/24' }
    if (-not (Test-Path (Join-Path $out 'diff-1.png'))) { throw 'identical frames: diff-1.png missing' }

    # 2. One tile blacked out: that tile is over, exit 1, outline image written.
    Set-Region (Join-Path $b 'shot-1.png') 0 0 20 20 ([Drawing.Color]::Black)
    $text = Invoke-Proof $a $b 2 $out 1
    if ($text -notmatch 'tiles_over=1/24') { throw 'black tile: expected tiles_over=1/24' }
    if ($text -notmatch 'worst=tile 1 ') { throw 'black tile: expected worst tile 1' }
    $diffPath = Join-Path $out 'diff-1.png'
    if (-not (Test-Path $diffPath)) { throw 'black tile: diff-1.png missing' }
    $diffBmp = [System.Drawing.Bitmap]::FromFile($diffPath)
    $corner = $diffBmp.GetPixel(0, 0)
    $diffBmp.Dispose()
    if ($corner.R -lt 200 -or $corner.G -gt 50 -or $corner.B -gt 50) {
        throw 'black tile: diff image did not outline the tile in red'
    }

    # 3. One-unit camera/dither noise: below tolerance 2, exit 0; above 0.5, exit 1.
    New-Shot (Join-Path $b 'shot-1.png') 120 80 ([Drawing.Color]::FromArgb(33, 33, 33))
    $text = Invoke-Proof $a $b 2 $out 0
    if ($text -notmatch 'tiles_over=0/24') { throw 'noise: tolerance 2 should pass' }
    $text = Invoke-Proof $a $b 0.5 $out 1
    if ($text -notmatch 'tiles_over=24/24') { throw 'noise: tolerance 0.5 should flag all tiles' }

    # 4. Different frame counts are refused, not compared.
    New-Shot (Join-Path $b 'shot-2.png') 120 80 ([Drawing.Color]::FromArgb(32, 32, 32))
    $text = Invoke-Proof $a $b 2 $out 2
    if ($text -notmatch 'refused:') { throw 'count mismatch: expected refusal' }

    # 5. Different dimensions are refused.
    Remove-Item (Join-Path $b 'shot-2.png')
    New-Shot (Join-Path $b 'shot-1.png') 60 40 ([Drawing.Color]::FromArgb(32, 32, 32))
    $text = Invoke-Proof $a $b 2 $out 2
    if ($text -notmatch 'refused:') { throw 'size mismatch: expected refusal' }

    Write-Host 'PASS: picture-proof'
}
catch {
    Write-Host ('FAIL: {0}' -f $_.Exception.Message)
    $failed = $true
}
finally {
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}

if ($failed) { exit 1 }
exit 0
