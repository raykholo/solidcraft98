# Helpers for test-install.ps1 and looks.ps1: windows, the remote control, and
# silent installs. Dot-source it.
$ErrorActionPreference = "Stop"
Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text; using System.Threading;
public static class Win {
  public struct RECT { public int Left, Top, Right, Bottom; }
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, StringBuilder l, uint f, uint ms, out IntPtr r);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, string l, uint f, uint ms, out IntPtr r);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint f);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint f, UIntPtr x);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int size);
  [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr p);
  [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr p);

  public static void Init() { SetProcessDPIAware(); }
  public static string Class(IntPtr h) { var s = new StringBuilder(200); GetClassName(h, s, 200); return s.ToString(); }
  public static string Text(IntPtr h) { var s = new StringBuilder(2000); IntPtr r; SendMessageTimeout(h, 0x000D, (IntPtr)2000, s, 2, 1000, out r); return s.ToString(); }
  public static int Pid(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return (int)p; }
  public static bool HasIcon(IntPtr h, int which) { IntPtr r; SendMessageTimeout(h, 0x007F, (IntPtr)which, (string)null, 2, 2000, out r); return r != IntPtr.Zero; }
  public static void ThemeChanged() { IntPtr r; SendMessageTimeout((IntPtr)0xFFFF, 0x001A, IntPtr.Zero, "ImmersiveColorSet", 2, 1000, out r); }
  public static void OnTop(IntPtr h, bool on) { SetWindowPos(h, (IntPtr)(on ? -1 : -2), 0, 0, 0, 0, 0x13); }
  public static IntPtr[] Top() { var l = new List<IntPtr>(); EnumWindows((h, x) => { if (IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero); return l.ToArray(); }
  public static IntPtr[] Kids(IntPtr w) { var l = new List<IntPtr>(); EnumChildWindows(w, (h, x) => { if (IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero); return l.ToArray(); }
  public static string[] WindowsOf(int pid) { var l = new List<string>(); EnumWindows((h, x) => { if (Pid(h) == pid) l.Add("    " + Class(h) + " '" + Text(h) + "' visible: " + IsWindowVisible(h) + ", enabled: " + IsWindowEnabled(h)); return true; }, IntPtr.Zero); return l.ToArray(); }
  public static IntPtr TopOfClass(string c) { foreach (var h in Top()) if (Class(h) == c) return h; return IntPtr.Zero; }
  public static RECT Rect(IntPtr h) { RECT r; if (DwmGetWindowAttribute(h, 9, out r, 16) != 0) GetWindowRect(h, out r); return r; }

  // A console window that flashes up is gone before a person, or a picture, can
  // say what it was. So a thread looks for new ones all the time.
  static readonly List<string> consoles = new List<string>();
  static bool IsConsole(IntPtr h) { var c = Class(h); return c == "ConsoleWindowClass" || c == "CASCADIA_HOSTING_WINDOW_CLASS"; }
  public static void WatchConsoles() {
    var known = new HashSet<IntPtr>(); foreach (var h in Top()) if (IsConsole(h)) known.Add(h);
    var t = new Thread(() => { while (true) { foreach (var h in Top()) if (IsConsole(h) && known.Add(h)) lock (consoles) consoles.Add(Text(h)); Thread.Sleep(15); } });
    t.IsBackground = true; t.Start();
  }
  public static string[] Consoles() { lock (consoles) return consoles.ToArray(); }
}
"@
[Win]::Init()

$AppId = "{6B0E4C1D-98A5-4F27-9C38-5D1F0A98C0DE}_is1"
$AppDir = Join-Path $env:LOCALAPPDATA "Programs\SolidCraft 98"
$AppExe = Join-Path $AppDir "SolidCraft98.exe"
$Docs = [Environment]::GetFolderPath("MyDocuments")
$SampleDir = Join-Path $Docs "SolidCraft 98"
$StartEntry = Join-Path ([Environment]::GetFolderPath("Programs")) "SolidCraft 98.lnk"

function Assert($what, $ok) {
    if (-not $ok) { throw "FAILED: $what" }
    "  ok: $what"
}

function Wait-Until($what, $seconds, [scriptblock]$test) {
    $end = (Get-Date).AddSeconds($seconds)
    while ($true) {
        $r = & $test
        if ($r) { return $r }
        if ((Get-Date) -gt $end) { throw "Waited $seconds seconds for $what" }
        Start-Sleep -Milliseconds 100
    }
}

# Runs a setup program or an uninstaller to its end, and returns its exit code.
function Invoke-Quietly($file, $log) {
    $p = Start-Process $file -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "`"/LOG=$log`"" -PassThru
    $null = $p.Handle       # without it there's no exit code later
    if (-not $p.WaitForExit(120000)) { throw "$file was still running after two minutes. See $log" }
    return $p.ExitCode
}

function Install-Quietly($file, $log) {
    $code = Invoke-Quietly $file $log
    if ($code -ne 0) {
        if (Test-Path $log) { Get-Content $log -Tail 40 | Out-Host }
        throw "$file ended with code $code"
    }
}

function Uninstall-Quietly($log) {
    $code = Invoke-Quietly (Join-Path $AppDir "unins000.exe") $log
    if ($code -ne 0) { throw "The uninstaller ended with code $code. See $log" }
    $null = Wait-Until "the program's folder to go" 30 { -not (Test-Path $AppDir) }
}

# Every entry in Installed apps that could be ours, wherever it is.
function Get-InstalledEntries {
    foreach ($root in "HKCU:\Software", "HKLM:\Software", "HKLM:\Software\WOW6432Node") {
        Get-ChildItem "$root\Microsoft\Windows\CurrentVersion\Uninstall" -ErrorAction SilentlyContinue |
            Get-ItemProperty | Where-Object { "$($_.DisplayName)" -like "SolidCraft 98*" }
    }
}

# The main window, once it's up and the splash screen is gone.
function Wait-App($p) {
    Wait-Until "SolidCraft 98's window" 60 {
        if ($p.HasExited) { throw "SolidCraft 98 ended by itself, with code $($p.ExitCode)" }
        $mine = @([Win]::Top() | Where-Object { [Win]::Pid($_) -eq $p.Id } | Where-Object { $r = [Win]::Rect($_); $r.Right -gt $r.Left -and $r.Bottom -gt $r.Top })
        $main = @($mine | Where-Object { [Win]::Text($_) -like "SolidCraft 98*" })
        if ($main.Count -and $mine.Count -eq 1) { $main[0] }
    }
}

# ---- the program's own remote control: one line in, an answer up to "." ----

function Connect-App([int]$port) {
    $c = Wait-Until "the remote control on port $port" 60 {
        try { New-Object System.Net.Sockets.TcpClient "127.0.0.1", $port } catch { $null }
    }
    $c.ReceiveTimeout = 60000
    $s = $c.GetStream()
    $latin = [Text.Encoding]::GetEncoding(28591)
    $w = New-Object IO.StreamWriter $s, $latin
    $w.NewLine = "`n"; $w.AutoFlush = $true
    @{ Client = $c; In = (New-Object IO.StreamReader $s, $latin); Out = $w }
}

function Ask-App($c, [string]$line) {
    $c.Out.WriteLine($line)
    $answer = @()
    while ($true) {
        $l = $c.In.ReadLine()
        if ($null -eq $l) { throw "SolidCraft 98 hung up after '$line'" }
        if ($l -eq ".") { break }
        $answer += $l -replace '^\.\.', '.'
    }
    $text = $answer -join "`n"
    if ($text -like "error:*") { throw "'$line' answered: $text" }
    $text
}

function Stop-App($c, $p) {
    $c.Out.WriteLine("quit")
    if (-not $p.WaitForExit(15000)) { throw "SolidCraft 98 did not quit" }
    $c.Client.Close()
}
