# Compare two folders of screenshots tile by tile, so a picture claim has a number.
#   tools\picture-proof.ps1 -A shots\baseline -B shots\candidate
#   tools\picture-proof.ps1 -A shots\baseline -B shots\candidate -Tolerance 2 -OutDir C:\proof
#
# The frame is split into a 6x4 grid. For each tile the script compares the mean
# absolute RGB difference of the two frames. A tile over -Tolerance is flagged,
# outlined in diff-<n>.png, and makes the command exit 1.
# Exit codes: 0 within tolerance, 1 a tile is over, 2 refused (bad input).
param(
    [Parameter(Mandatory = $true)][string]$A,
    [Parameter(Mandatory = $true)][string]$B,
    [double]$Tolerance = 2,
    [string]$OutDir,
    [int]$GridX = 6,
    [int]$GridY = 4
)

$ErrorActionPreference = 'Stop'
$fmt = [Globalization.CultureInfo]::InvariantCulture
Add-Type -AssemblyName System.Drawing

if (-not ('PP' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public sealed class PPTileResult {
    public int Tiles;
    public int Over;
    public int Worst;
    public double WorstDiff;
    public double MeanDiff;
    public double[] MeanDiffByTile;
    public double[] MeanA;
    public double[] MeanB;
}

public static class PP {
    public static PPTileResult Compare(Bitmap a, Bitmap b, int gx, int gy, double tol) {
        if (a.Width != b.Width || a.Height != b.Height)
            throw new ArgumentException("frame sizes differ");
        if (gx < 1 || gy < 1 || a.Width < gx || a.Height < gy)
            throw new ArgumentException("frame is smaller than the tile grid");

        int w = a.Width, h = a.Height, tiles = gx * gy;
        var r = new PPTileResult {
            Tiles = tiles,
            MeanDiffByTile = new double[tiles],
            MeanA = new double[tiles * 3],
            MeanB = new double[tiles * 3]
        };
        BitmapData ad = null, bd = null;
        try {
            ad = a.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            bd = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            int stride = Math.Abs(ad.Stride);
            byte[] ab = new byte[stride * h];
            byte[] bb = new byte[stride * h];
            Marshal.Copy(ad.Scan0, ab, 0, ab.Length);
            Marshal.Copy(bd.Scan0, bb, 0, bb.Length);

            long[] count = new long[tiles];
            double[] sum = new double[tiles];
            for (int y = 0; y < h; y++) {
                int ty = y * gy / h;
                int row = y * stride;
                for (int x = 0; x < w; x++) {
                    int tx = x * gx / w;
                    int o = row + x * 4;
                    int bA = ab[o], gA = ab[o + 1], rA = ab[o + 2];
                    int bB = bb[o], gB = bb[o + 1], rB = bb[o + 2];
                    int idx = ty * gx + tx;
                    sum[idx] += (Math.Abs(bA - bB) + Math.Abs(gA - gB) + Math.Abs(rA - rB)) / 3.0;
                    count[idx]++;
                    r.MeanA[idx * 3] += rA;
                    r.MeanA[idx * 3 + 1] += gA;
                    r.MeanA[idx * 3 + 2] += bA;
                    r.MeanB[idx * 3] += rB;
                    r.MeanB[idx * 3 + 1] += gB;
                    r.MeanB[idx * 3 + 2] += bB;
                }
            }

            double total = 0;
            int over = 0, worst = 0;
            double worstDiff = -1;
            for (int i = 0; i < tiles; i++) {
                double mean = count[i] > 0 ? sum[i] / count[i] : 0;
                r.MeanDiffByTile[i] = mean;
                total += sum[i];
                if (count[i] > 0) {
                    r.MeanA[i * 3] /= count[i];
                    r.MeanA[i * 3 + 1] /= count[i];
                    r.MeanA[i * 3 + 2] /= count[i];
                    r.MeanB[i * 3] /= count[i];
                    r.MeanB[i * 3 + 1] /= count[i];
                    r.MeanB[i * 3 + 2] /= count[i];
                }
                if (mean > tol) over++;
                if (mean > worstDiff) { worstDiff = mean; worst = i; }
            }
            r.MeanDiff = total / (w * h);
            r.Over = over;
            r.Worst = worst;
            r.WorstDiff = worstDiff;
            return r;
        }
        finally {
            if (ad != null) a.UnlockBits(ad);
            if (bd != null) b.UnlockBits(bd);
        }
    }
}
'@
}

function Open-Bitmap([string]$path) {
    $src = [System.Drawing.Bitmap]::FromFile($path)
    if ($src.PixelFormat -eq [System.Drawing.Imaging.PixelFormat]::Format32bppArgb) {
        return $src
    }
    $dst = New-Object System.Drawing.Bitmap($src.Width, $src.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($dst)
    $g.DrawImage($src, 0, 0, $src.Width, $src.Height)
    $g.Dispose()
    $src.Dispose()
    return $dst
}

function Save-Diff([string]$source, [string]$path, $result) {
    $base = Open-Bitmap $source
    $out = New-Object System.Drawing.Bitmap($base.Width, $base.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($out)
    $g.DrawImageUnscaled($base, 0, 0)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Red, [Math]::Max(2, [int]($base.Width / 400)))
    for ($ty = 0; $ty -lt $GridY; $ty++) {
        for ($tx = 0; $tx -lt $GridX; $tx++) {
            $idx = $ty * $GridX + $tx
            if ($result.MeanDiffByTile[$idx] -le $Tolerance) { continue }
            $x0 = [int][Math]::Floor($base.Width * $tx / [double]$GridX)
            $x1 = [int][Math]::Floor($base.Width * ($tx + 1) / [double]$GridX)
            $y0 = [int][Math]::Floor($base.Height * $ty / [double]$GridY)
            $y1 = [int][Math]::Floor($base.Height * ($ty + 1) / [double]$GridY)
            $g.DrawRectangle($pen, $x0, $y0, [Math]::Max(1, $x1 - $x0 - 1), [Math]::Max(1, $y1 - $y0 - 1))
        }
    }
    $pen.Dispose()
    $g.Dispose()
    $out.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
    $base.Dispose()
}

function Get-Pngs([string]$path) {
    return @(Get-ChildItem -LiteralPath $path -File -Filter '*.png' | Sort-Object Name)
}

try {
    if ($Tolerance -lt 0) { throw 'tolerance must not be negative' }
    if ($GridX -lt 1 -or $GridY -lt 1) { throw 'grid must be at least 1x1' }
    if (-not (Test-Path -LiteralPath $A -PathType Container)) { throw "A is not a folder: $A" }
    if (-not (Test-Path -LiteralPath $B -PathType Container)) { throw "B is not a folder: $B" }

    $aFiles = Get-Pngs $A
    $bFiles = Get-Pngs $B
    if ($aFiles.Count -eq 0) { throw "no PNG frames in A: $A" }
    if ($bFiles.Count -eq 0) { throw "no PNG frames in B: $B" }
    if ($aFiles.Count -ne $bFiles.Count) {
        throw ("frame counts differ: A has {0}, B has {1}" -f $aFiles.Count, $bFiles.Count)
    }

    if (-not $OutDir) {
        $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('picture-proof-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    }
    if (-not (Test-Path -LiteralPath $OutDir)) {
        New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    }

    Write-Host ([string]::Format($fmt, "picture proof: {0} pair(s), {1}x{2} tiles, tolerance {3:0.###}", $aFiles.Count, $GridX, $GridY, $Tolerance))
    $overall = $false
    for ($i = 0; $i -lt $aFiles.Count; $i++) {
        $aPath = $aFiles[$i].FullName
        $bPath = $bFiles[$i].FullName
        $aBmp = Open-Bitmap $aPath
        $bBmp = Open-Bitmap $bPath
        try {
            if ($aBmp.Width -ne $bBmp.Width -or $aBmp.Height -ne $bBmp.Height) {
                throw ("pair {0}: sizes differ ({1}x{2} vs {3}x{4})" -f ($i + 1), $aBmp.Width, $aBmp.Height, $bBmp.Width, $bBmp.Height)
            }
            $result = [PP]::Compare($aBmp, $bBmp, $GridX, $GridY, $Tolerance)
            Write-Host ([string]::Format($fmt,
                "pair {0} tiles_over={1}/{2} worst=tile {3} diff={4:0.###} mean={5:0.###}  A={6} B={7}",
                ($i + 1), $result.Over, $result.Tiles, ($result.Worst + 1), $result.WorstDiff,
                $result.MeanDiff, $aFiles[$i].Name, $bFiles[$i].Name))
            $diffPath = Join-Path $OutDir ('diff-{0}.png' -f ($i + 1))
            Save-Diff $aPath $diffPath $result
            Write-Host ("  {0}" -f $diffPath)
            if ($result.Over -gt 0) { $overall = $true }
        }
        finally {
            $aBmp.Dispose()
            $bBmp.Dispose()
        }
    }

    if ($overall) {
        Write-Host 'picture proof: FAIL (a tile is over tolerance)'
        exit 1
    }
    Write-Host 'picture proof: PASS (all tiles within tolerance)'
    exit 0
}
catch {
    Write-Host ("refused: {0}" -f $_.Exception.Message)
    exit 2
}
