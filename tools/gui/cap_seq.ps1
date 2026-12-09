param(
  [string]$Out = "D:\Projects\dytfyx\_shots\glory\frames",
  [int]$Sec = 5,
  [int]$Fps = 10,
  [int]$X = 814,
  [int]$Y = 11,
  [int]$W = 809,
  [int]$H = 1478
)
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
$sig = @'
using System;
using System.Runtime.InteropServices;
public class WD { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
'@
if (-not ([System.Management.Automation.PSTypeName]'WD').Type) { Add-Type -TypeDefinition $sig }
[void][WD]::SetProcessDPIAware()

if (-not (Test-Path $Out)) { New-Item -ItemType Directory -Path $Out -Force | Out-Null }
$rect = New-Object System.Drawing.Rectangle($X, $Y, $W, $H)
$interval = [int](1000 / $Fps)
$total = $Sec * $Fps
$sw = [System.Diagnostics.Stopwatch]::StartNew()
for ($i = 0; $i -lt $total; $i++) {
  $bmp = New-Object System.Drawing.Bitmap($W, $H)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($X, $Y, 0, 0, $bmp.Size)
  $g.Dispose()
  $path = Join-Path $Out ("f{0:d3}.png" -f $i)
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  $target = ($i + 1) * $interval
  $sleep = $target - $sw.ElapsedMilliseconds
  if ($sleep -gt 0) { Start-Sleep -Milliseconds $sleep }
}
"CAPTURED $total frames -> $Out"