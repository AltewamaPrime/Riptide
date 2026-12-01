# Focuses the running game window and presses Enter, so an unattended test can
# leave the title's play menu and reach the world. For test runs only.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\focus-and-enter.ps1 [-Presses 2]
#
# Why: the layer hosts the game inside victory*.exe, so the window belongs to
# that process. A test that only starts the executable stays in the menu unless
# the window is foreground and Enter is sent -- and a background window cannot
# be focused by a plain SetForegroundWindow call, hence the AttachThreadInput.
param(
    [int]$Presses = 2,
    [int]$TimeoutSeconds = 180
)

Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class FZ {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
  [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  public static IntPtr Best(uint pid) {
    IntPtr best = IntPtr.Zero; long area = 0;
    EnumWindows((h, l) => {
      uint q; GetWindowThreadProcessId(h, out q);
      if (q == pid && IsWindowVisible(h) && GetWindowTextLength(h) > 0) {
        RECT r; GetClientRect(h, out r);
        long a = (long)(r.R - r.L) * (r.B - r.T);
        if (a > area) { area = a; best = h; }
      }
      return true;
    }, IntPtr.Zero);
    return best;
  }
  public static bool Force(IntPtr h) {
    ShowWindow(h, 5); BringWindowToTop(h); SetForegroundWindow(h);
    uint pid; uint t = GetWindowThreadProcessId(h, out pid);
    uint me = GetCurrentThreadId();
    AttachThreadInput(me, t, true);
    bool ok = SetForegroundWindow(h);
    AttachThreadInput(me, t, false);
    return ok;
  }
  public static void Enter() {
    keybd_event(0x0D, 0, 0, UIntPtr.Zero);
    System.Threading.Thread.Sleep(80);
    keybd_event(0x0D, 0, 2, UIntPtr.Zero);
  }
}
'@


$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$p = $null
while (-not $p -and (Get-Date) -lt $deadline) {
    $p = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'victory*' -or $_.ProcessName -like 'game_scarlett*' } | Select-Object -First 1
    if (-not $p) { Start-Sleep -Seconds 2 }
}
if (-not $p) { Write-Output "no victory/game process within $TimeoutSeconds s"; exit 2 }

$h = [IntPtr]::Zero
while ($h -eq [IntPtr]::Zero -and (Get-Date) -lt $deadline) {
    $h = [FZ]::Best([uint32]$p.Id)
    if ($h -eq [IntPtr]::Zero) { Start-Sleep -Seconds 1 }
}
if ($h -eq [IntPtr]::Zero) { Write-Output "no visible window for $($p.ProcessName)"; exit 3 }

for ($i = 0; $i -lt $Presses; $i++) {
    [void][FZ]::Force($h)
    Start-Sleep -Milliseconds 700
    [FZ]::Enter()
    Start-Sleep -Seconds 2
    $fg = [FZ]::GetForegroundWindow()
    Write-Output "press $($i + 1): foreground=$([bool]($fg -eq $h)) process=$($p.ProcessName)"
}

# The menu is gone when the log starts printing draws; say what to look for.
Write-Output "If it stayed in the menu: focus the window once by hand, then re-run; a plain"
Write-Output "SetForegroundWindow from a background process can be refused by Windows."
exit 0
