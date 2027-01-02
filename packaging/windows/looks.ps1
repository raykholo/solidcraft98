# Goes through the real setup program like a person, in light, in dark, and in
# German, and photographs every page. Then the program: its first screen, the
# taskbar, the Start menu, About, and one real error. A page or a picture that
# doesn't come stops it.
#
#   looks.ps1 -Setup <new setup> -OldSetup <older setup> -Out <folder>
param(
    [Parameter(Mandatory)] [string] $Setup,
    [Parameter(Mandatory)] [string] $OldSetup,
    [Parameter(Mandatory)] [string] $Out,
    [string] $Logs = "installer-logs"
)
. (Join-Path $PSScriptRoot "lib.ps1")
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
New-Item -ItemType Directory -Force $Out, $Logs | Out-Null
$Out, $Logs, $Setup, $OldSetup = $Out, $Logs, $Setup, $OldSetup | ForEach-Object { (Resolve-Path $_).Path }
$theme = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
if (-not (Test-Path $theme)) { New-Item -Force $theme | Out-Null }

# What each page says at its top, in English and in German.
$pages = @(
    @("welcome", "^(Welcome to|Willkommen zum)"), @("license", "^(License Agreement|Lizenzvereinbarung)$"),
    @("folder", "^(Select Destination Location|Ziel-Ordner w.hlen)$"), @("shortcuts", "^(Select Additional Tasks|Zus.tzliche Aufgaben ausw.hlen)$"),
    @("ready", "^(Ready to Install|Bereit zur Installation\.)$"), @("close-open-copy", "^(Preparing to Install|Vorbereitung der Installation)$"),
    @("installing", "^(Installing|Installiere \.\.\.)$"), @("finished", "^(Completing the|Beenden des)"))

function Save-Area($r, $name) {
    $bmp = New-Object System.Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.Left, $r.Top, 0, 0, $bmp.Size)
    $bmp.Save((Join-Path $Out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    "  picture: $name.png"
}

function Save-Window($h, $name) {
    [Win]::OnTop($h, $true)
    $null = [Win]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 400
    Save-Area ([Win]::Rect($h)) $name
}

function Save-Screen($name) {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $r = New-Object Win+RECT
    $r.Left, $r.Top, $r.Right, $r.Bottom = $b.Left, $b.Top, $b.Right, $b.Bottom
    Save-Area $r $name
}

function Get-Page($wizard) {
    foreach ($k in [Win]::Kids($wizard)) {
        $t = [Win]::Text($k)
        foreach ($p in $pages) { if ($t -match $p[1]) { return $p[0] } }
    }
}

function Find-Button($wizard, $words) {
    [Win]::Kids($wizard) | Where-Object { ([Win]::Text($_) -replace '[&<>]', '').Trim() -match $words } | Select-Object -First 1
}

function Press($button) { $null = [Win]::PostMessage($button, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) }

# One walk through the wizard. Returns the pages it saw.
function Step-Wizard($name, $language) {
    $setupProcess = Start-Process $Setup -ArgumentList "/LANG=$language", "`"/LOG=$Logs\looks-$name.log`"" -PassThru
    $w = Wait-Until "the setup program's window ($name)" 60 { $x = [Win]::TopOfClass("TWizardForm"); if ($x -ne [IntPtr]::Zero) { $x } }
    $seen = @()
    while ($true) {
        $last = if ($seen.Count) { $seen[-1] } else { "" }
        $page = Wait-Until "the page after '$last' ($name)" 120 { $x = Get-Page $w; if ($x -and $x -ne $last) { $x } }
        $seen += $page
        if ($page -eq "installing") {
            # Over in a second. Painted, held still for the picture, let go.
            $label = [Win]::Kids($w) | Where-Object { [Win]::Text($_) -match $pages[6][1] } | Select-Object -First 1
            Start-Sleep -Milliseconds 40
            # Never while it closes an open copy: that needs Setup awake.
            $end = (Get-Date).AddSeconds(40)
            while ([Win]::Kids($w) | Where-Object { [Win]::Text($_) -match "^(Closing applications|Anwendungen werden geschlossen)" }) {
                if ((Get-Date) -gt $end) {
                    Get-Process SolidCraft98 -ErrorAction SilentlyContinue | ForEach-Object { "  still open: process $($_.Id), answers: $($_.Responding)"; [Win]::WindowsOf($_.Id) } | Out-Host
                    throw "Setup could not close the open copy ($name)"
                }
                Start-Sleep -Milliseconds 5
            }
            $worker = Get-Process -Id ([Win]::Pid($w))
            $null = [Win]::NtSuspendProcess($worker.Handle)
            try {
                if (-not $label -or -not [Win]::IsWindowVisible($label)) { throw "The page that copies the files was gone before its picture ($name)" }
                Start-Sleep -Milliseconds 60
                Save-Area ([Win]::Rect($w)) "installer-$name-$($seen.Count)-$page" | Out-Host
            }
            finally { $null = [Win]::NtResumeProcess($worker.Handle) }
            continue
        }
        if ($page -eq "license") {
            $null = [Win]::SetForegroundWindow($w)
            Press (Find-Button $w "^(I accept the agreement|Ich akzeptiere die Vereinbarung)$")
        }
        $next = Wait-Until "a button to go on from '$page' ($name)" 30 {
            $b = Find-Button $w "^(Next|Install|Finish|Weiter|Installieren|Fertigstellen)$"
            if ($b -and [Win]::IsWindowEnabled($b)) { $b }
            elseif ($page -eq "close-open-copy" -and (Get-Page $w) -ne $page) { "passed" }
        }
        if ($next -is [string]) {
            # Nothing was open, so Setup only looked and went on by itself.
            $seen = @($seen | Select-Object -SkipLast 1)
            continue
        }
        Save-Window $w "installer-$name-$($seen.Count)-$page" | Out-Host
        Press $next
        if ($page -eq "finished") { break }
    }
    if (-not $setupProcess.WaitForExit(30000)) { throw "The setup program stayed open ($name)" }
    $seen
}

function Assert-Pages($seen, $want) { Assert "pages: $($want -join ', ')" (($seen -join ",") -eq ($want -join ",")) }

function Get-App { Wait-Until "SolidCraft 98 to open by itself" 40 { Get-Process SolidCraft98 -ErrorAction SilentlyContinue | Select-Object -First 1 } }

[Win]::WatchConsoles()
$all = "welcome", "license", "folder", "shortcuts", "ready", "installing", "finished"

foreach ($run in @(@("light", "english", 1), @("dark", "english", 0), @("german", "german", 1))) {
    $name, $language, $light = $run
    "Setup, $name"
    Set-ItemProperty $theme AppsUseLightTheme $light -Type DWord
    Set-ItemProperty $theme SystemUsesLightTheme $light -Type DWord
    [Win]::ThemeChanged()
    Assert-Pages (Step-Wizard $name $language) $all
    $p = Get-App
    $h = Wait-App $p
    "  SolidCraft 98 opened from the last page"
    if ($name -ne "german") {
        Start-Sleep -Seconds 1
        Save-Window $h "first-screen-$name"
        Save-Area ([Win]::Rect([Win]::FindWindow("Shell_TrayWnd", [NullString]::Value))) "taskbar-$name"
        [Win]::OnTop($h, $false)
        Save-Screen "desktop-$name"
        # the Start menu: the Windows key, and the name typed into it
        [Win]::keybd_event(0x5B, 0, 0, [UIntPtr]::Zero); [Win]::keybd_event(0x5B, 0, 2, [UIntPtr]::Zero)
        Start-Sleep -Seconds 2
        [System.Windows.Forms.SendKeys]::SendWait("SolidCraft 98")
        Start-Sleep -Seconds 12
        Save-Screen "start-menu-$name"
        [System.Windows.Forms.SendKeys]::SendWait("{ESC}{ESC}")
    }
    $p.Kill(); $p.WaitForExit()
    if ($name -eq "light") {
        # and the entry itself, in the folder behind the Start menu
        Assert "the Start menu entry is there" (Test-Path $StartEntry)
        $folder = Split-Path $StartEntry
        Start-Process explorer.exe -ArgumentList "/select,`"$StartEntry`""
        $e = Wait-Until "the folder's window" 30 { $x = [Win]::TopOfClass("CabinetWClass"); if ($x -ne [IntPtr]::Zero) { $x } }
        Start-Sleep -Seconds 2
        Save-Window $e "start-menu-entry"
        $null = [Win]::PostMessage($e, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    }
    Uninstall-Quietly "$Logs\looks-$name-uninstall.log"
}

"Setup over an open copy"
foreach ($run in @(@("upgrade-light", 1, $OldSetup), @("upgrade-dark", 0, $null))) {
    $name, $light, $first = $run
    Set-ItemProperty $theme AppsUseLightTheme $light -Type DWord
    [Win]::ThemeChanged()
    if ($first) { Install-Quietly $first "$Logs\looks-old.log" }
    $open = Start-Process $AppExe -PassThru
    $null = Wait-App $open
    $seen = Step-Wizard $name "english"
    Assert-Pages $seen ("welcome", "license", "shortcuts", "ready", "close-open-copy", "installing", "finished")
    Assert "setup closed the open copy" ($open.HasExited)
    $p = Get-App
    $null = Wait-App $p
    $p.Kill(); $p.WaitForExit()
}
Set-ItemProperty $theme AppsUseLightTheme 1 -Type DWord
[Win]::ThemeChanged()

"The program"
$work = Join-Path ([IO.Path]::GetTempPath()) ("sc98-looks-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory $work | Out-Null
Copy-Item -LiteralPath (Join-Path $SampleDir "Mounting Plate.sc98") $work
subst S: $work
if ($LASTEXITCODE) { throw "No drive S: to take away again" }
try {
    $p = Start-Process $AppExe -ArgumentList "/REMOTE:9803" -PassThru
    $c = Connect-App 9803
    $h = Wait-App $p
    [Win]::OnTop($h, $true)
    $null = Ask-App $c "menu Help > About SolidCraft 98..."
    $null = Ask-App $c "wait 300"
    $about = Wait-Until "the About window" 15 { [Win]::Top() | Where-Object { [Win]::Text($_) -eq "About SolidCraft 98" } | Select-Object -First 1 }
    Save-Window $about "about"
    $null = Ask-App $c "key esc"
    # A part opened from a drive that is then unplugged, and saved.
    foreach ($l in "menu File > Open...", "wait 1000", "type S:\Mounting Plate.sc98", "key enter", "wait 1500") { $null = Ask-App $c $l }
    Save-Window $h "sample-open"
}
finally { subst S: /D }
$null = Ask-App $c "menu File > Save"
$null = Ask-App $c "wait 500"
$box = Wait-Until "the error" 15 { [Win]::Top() | Where-Object { [Win]::Class($_) -eq "#32770" -and [Win]::Pid($_) -eq $p.Id } | Select-Object -First 1 }
$said = Ask-App $c "look"
Save-Window $box "error"
Save-Screen "error-screen"
Assert "the error names the file and the folder" ($said.Contains("S:\Mounting Plate.sc98") -and $said.Contains("The folder 'S:\' is not there."))

"The uninstaller, with the program open"
$u = Start-Process (Join-Path $AppDir "unins000.exe") -PassThru
$box = Wait-Until "the uninstaller's message" 30 { [Win]::Top() | Where-Object { [Win]::Text($_) -match "^(SolidCraft 98 )?Uninstall$" } | Select-Object -First 1 }
Save-Window $box "uninstall-while-open"
$null = [Win]::PostMessage($box, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $u.WaitForExit(30000)) { throw "The uninstaller stayed open" }
Assert "it left the program alone" ((Test-Path $AppExe) -and -not $p.HasExited)
Stop-App $c $p
$u = Start-Process (Join-Path $AppDir "unins000.exe") -PassThru
$box = Wait-Until "the uninstaller's question" 30 { [Win]::Top() | Where-Object { [Win]::Text($_) -match "^(SolidCraft 98 )?Uninstall$" } | Select-Object -First 1 }
Save-Window $box "uninstall"
foreach ($m in 0x0111, 0x0466) { $null = [Win]::PostMessage($box, $m, [IntPtr]7, [IntPtr]::Zero) }     # No
if (-not $u.WaitForExit(30000)) { throw "The uninstaller stayed open after a No" }
Assert "a No keeps the program" (Test-Path $AppExe)
Uninstall-Quietly "$Logs\looks-uninstall.log"

Assert "no console window appeared" ([Win]::Consoles().Count -eq 0)
$n = @(Get-ChildItem $Out -Filter *.png).Count
"$n pictures"
