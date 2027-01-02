# Installs, upgrades, and removes SolidCraft 98 the way people do, and checks
# what is there after each step. Meant for a machine nobody works on: it
# writes into Documents and the Start menu of whoever runs it.
#
#   test-install.ps1 -Setup <new setup> -OldSetup <older setup> -OldZip <folder of the unpacked 1.3.2 zip> -Version 1.4.0 -OldVersion 1.3.9 -Exe <the new SolidCraft98.exe>
param(
    [Parameter(Mandatory)] [string] $Setup,
    [Parameter(Mandatory)] [string] $OldSetup,
    [Parameter(Mandatory)] [string] $OldZip,
    [Parameter(Mandatory)] [string] $Exe,
    [Parameter(Mandatory)] [string] $Version,
    [Parameter(Mandatory)] [string] $OldVersion,
    [string] $Logs = "installer-logs"
)
. (Join-Path $PSScriptRoot "lib.ps1")
New-Item -ItemType Directory -Force $Logs | Out-Null
$Logs = (Resolve-Path $Logs).Path
$Setup, $OldSetup, $OldZip, $Exe = $Setup, $OldSetup, $OldZip, $Exe | ForEach-Object { (Resolve-Path $_).Path }
$vb = "HKCU:\Software\VB and VBA Program Settings"
$samples = "Flange.solidcraft", "Mounting Plate.sc98", "Plate with holes.solidcraft", "Revolved parts.solidcraft"

function Hash($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }

# Every file and key where an installer could leave something.
function Get-Traces {
    $dirs = (Join-Path $env:LOCALAPPDATA "Programs"), $Docs, [Environment]::GetFolderPath("Programs"),
            [Environment]::GetFolderPath("CommonPrograms"), [Environment]::GetFolderPath("Desktop")
    Get-ChildItem $dirs -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }
    foreach ($k in "HKCU:\Software", "HKCU:\Software\Classes", "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall") {
        Get-ChildItem $k -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }
    }
}

function Assert-Installed($version, $hash) {
    $e = @(Get-InstalledEntries)
    Assert "one entry in Installed apps" ($e.Count -eq 1)
    Assert "its name, version, and publisher" ($e[0].DisplayName -eq "SolidCraft 98" -and $e[0].DisplayVersion -eq $version -and $e[0].Publisher -eq "SolidCraft 98 project")
    Assert "its icon is there, and its size is given" ((Test-Path $e[0].DisplayIcon) -and $e[0].EstimatedSize -gt 1000)
    Assert "the program is the one in this setup" ((Hash $AppExe) -eq $hash)
    Assert "it is in the Start menu" (Test-Path $StartEntry)
}

[Win]::WatchConsoles()
Assert "nothing is installed yet" (-not (Get-InstalledEntries) -and -not (Test-Path $AppDir) -and -not (Test-Path $SampleDir))
$before = @(Get-Traces)

"1. The 1.3.2 zip, unpacked and used"
$oldExe = Join-Path $OldZip "SolidCraft98.exe"
$design = Join-Path $Docs "My bracket.sc98"
$p = Start-Process $oldExe -ArgumentList "/REMOTE:9801" -WorkingDirectory $OldZip -PassThru
$c = Connect-App 9801
[Win]::OnTop((Wait-App $p), $true)
foreach ($l in "menu Sketch > Rectangle...", "key enter", "menu Features > Extrude...", "key enter", "menu File > Save As...", "wait 1000", "type $design", "key enter") { $null = Ask-App $c $l }
$null = Wait-Until "the saved part" 20 { Test-Path $design }
Stop-App $c $p
Assert "1.3.2 keeps no settings of its own" (-not (Test-Path $vb))
# It keeps none, but a VB program's would be here, so they must be safe here.
New-Item "$vb\SolidCraft 98\Test" -Force | Out-Null
Set-ItemProperty "$vb\SolidCraft 98\Test" Keep "me"
$mine = Hash $design
$zipFiles = @(Get-ChildItem $OldZip -Recurse -File | ForEach-Object { "$($_.FullName) $(Hash $_.FullName)" })

function Assert-UserFiles {
    Assert "the saved part is as it was" ((Hash $design) -eq $mine)
    Assert "the settings are as they were" ((Get-ItemProperty "$vb\SolidCraft 98\Test").Keep -eq "me")
}

"2. Setup $Version beside it"
Install-Quietly $Setup "$Logs\install-beside-zip.log"
Assert-Installed $Version (Hash $Exe)
Assert-UserFiles
Assert "the unpacked 1.3.2 is as it was" (-not (Compare-Object $zipFiles @(Get-ChildItem $OldZip -Recurse -File | ForEach-Object { "$($_.FullName) $(Hash $_.FullName)" })))
Assert "the samples are in Documents" (-not ($samples | Where-Object { -not (Test-Path (Join-Path $SampleDir $_)) }))
Uninstall-Quietly "$Logs\uninstall-1.log"
Assert "no entry in Installed apps is left" (-not (Get-InstalledEntries))

"3. Setup $OldVersion, then $Version over it, with the program open"
Install-Quietly $OldSetup "$Logs\install-old.log"
Assert-Installed $OldVersion (Hash $oldExe)
$changed = Join-Path $SampleDir "Mounting Plate.sc98"
Copy-Item -LiteralPath $design $changed -Force
Remove-Item -LiteralPath (Join-Path $SampleDir "Flange.solidcraft")
$p = Start-Process $AppExe -PassThru
$null = Wait-App $p
Install-Quietly $Setup "$Logs\upgrade.log"
Assert "setup closed the open copy" ($p.HasExited)
Assert-Installed $Version (Hash $Exe)
Assert-UserFiles
Assert "a changed sample is not written over" ((Hash $changed) -eq $mine)
Assert "a missing sample is back" (Test-Path (Join-Path $SampleDir "Flange.solidcraft"))

"4. The installed program"
$p = Start-Process $AppExe -PassThru
$h = Wait-App $p
Assert "its window has our icon" ([Win]::HasIcon($h, 1) -and [Win]::HasIcon($h, 0))
Assert "it uses no network unless told to" (-not (Get-NetTCPConnection -OwningProcess $p.Id -ErrorAction SilentlyContinue) -and -not (Get-NetUDPEndpoint -OwningProcess $p.Id -ErrorAction SilentlyContinue))
$code = Invoke-Quietly (Join-Path $AppDir "unins000.exe") "$Logs\uninstall-open.log"
Assert "the uninstaller leaves an open copy alone" ($code -ne 0 -and (Test-Path $AppExe) -and -not $p.HasExited -and @(Get-InstalledEntries).Count -eq 1)
$p.Kill(); $p.WaitForExit()
$p = Start-Process $AppExe -ArgumentList "/REMOTE:9802" -PassThru
$c = Connect-App 9802
[Win]::OnTop((Wait-App $p), $true)
$null = Ask-App $c "menu Help > About SolidCraft 98..."
$about = Ask-App $c "look"
foreach ($words in "Version $Version ", "MIT License", "Credits:", "Nothing leaves your computer.", "/REMOTE") { Assert "About says '$words'" ($about.Contains($words)) }
Stop-App $c $p

"5. Removing it"
Uninstall-Quietly "$Logs\uninstall-2.log"
Assert-UserFiles
Assert "the changed sample is still there" ((Hash $changed) -eq $mine)
$allowed = @($design, $SampleDir) + @($samples | ForEach-Object { Join-Path $SampleDir $_ }) + "HKEY_CURRENT_USER\Software\VB and VBA Program Settings"
$left = @(Get-Traces | Where-Object { $before -notcontains $_ -and $allowed -notcontains $_ })
$left | ForEach-Object { "  left behind: $_" }
Assert "nothing but the user's own files is left" ($left.Count -eq 0)
Assert "no console window appeared" ([Win]::Consoles().Count -eq 0)

# Back to how it was, for the pictures.
Remove-Item -LiteralPath $design, $SampleDir -Recurse
Remove-Item "$vb\SolidCraft 98" -Recurse
"All of it passed."
