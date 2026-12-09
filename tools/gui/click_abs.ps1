param(
  [Parameter(Mandatory=$true)][int]$Px,
  [Parameter(Mandatory=$true)][int]$Py,
  [int]$ShotW = 1821,
  [int]$ShotH = 1138
)

# 绝对坐标点击：把「截图像素」换算成「物理像素」，绕过 0-1000 相对坐标的缩放歧义。
# 用法： powershell -File click_abs.ps1 -Px 1434 -Py 862
Add-Type -AssemblyName System.Windows.Forms

$sig = @'
using System;
using System.Runtime.InteropServices;
public class Win {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
}
'@
if (-not ([System.Management.Automation.PSTypeName]'Win').Type) { Add-Type -TypeDefinition $sig }

[void][Win]::SetProcessDPIAware()
Start-Sleep -Milliseconds 120

$sw = [Win]::GetSystemMetrics(0)
$sh = [Win]::GetSystemMetrics(1)
$ax = [int][math]::Round($Px * $sw / $ShotW)
$ay = [int][math]::Round($Py * $sh / $ShotH)

[void][Win]::SetCursorPos($ax, $ay)
Start-Sleep -Milliseconds 150
[Win]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)   # left down
Start-Sleep -Milliseconds 60
[Win]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)   # left up

$pos = [System.Windows.Forms.Cursor]::Position
"SHOT($Px,$Py) -> PHYS($ax,$ay)  screen=${sw}x${sh}  cursor=$($pos.X),$($pos.Y)"