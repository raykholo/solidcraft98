# Makes SolidCraft98-<version>-Setup.exe and its SHA-256 sum. Used by CI; works
# on any Windows PC with Inno Setup 6.7 or newer, and Python 3 with Pillow.
#
#   packaging\windows\build.ps1 -Exe out\SolidCraft98.exe -Version 1.4.0 -Inno C:\inno -Out installer
#
# Any missing picture, file, or text stops it: there is no plain installer to fall back to.
param(
    [Parameter(Mandatory)] [string] $Exe,
    [Parameter(Mandatory)] [string] $Version,
    [Parameter(Mandatory)] [string] $Inno,
    [string] $Out = "installer"
)
$ErrorActionPreference = "Stop"
if ($Version -notmatch '^\d{1,4}\.\d{1,4}\.\d{1,4}$') { throw "The version is '$Version', and should look like 1.4.0" }
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$art = Join-Path ([IO.Path]::GetTempPath()) ("sc98-art-" + [guid]::NewGuid().ToString("N"))

python (Join-Path $PSScriptRoot "art.py") $art
if ($LASTEXITCODE) { throw "The installer's pictures could not be drawn" }

& (Join-Path $Inno "ISCC.exe") /Q "/DVersion=$Version" "/DExe=$Exe" "/DArt=$art" "/O$Out" (Join-Path $PSScriptRoot "solidcraft98.iss") | Out-Host
if ($LASTEXITCODE) { throw "Inno Setup could not build the installer" }

$setup = Join-Path $Out "SolidCraft98-$Version-Setup.exe"
if (-not (Test-Path $setup)) { throw "Inno Setup did not write $setup" }
$info = (Get-Item $setup).VersionInfo
foreach ($want in @(@("ProductName", "SolidCraft 98"), @("CompanyName", "SolidCraft 98 project"), @("ProductVersion", $Version), @("FileVersion", $Version))) {
    $have = "$($info.($want[0]))".Trim()
    if ($have -ne $want[1]) { throw "$setup says $($want[0]) '$have', and should say '$($want[1])'" }
}
$hash = (Get-FileHash $setup -Algorithm SHA256).Hash.ToLower()
[IO.File]::WriteAllText((Join-Path $Out "SHA256SUMS-windows-installer.txt"), "$hash  $(Split-Path -Leaf $setup)`n")
"{0}: {1:N0} bytes, {2}" -f (Split-Path -Leaf $setup), (Get-Item $setup).Length, $hash
