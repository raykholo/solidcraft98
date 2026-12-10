# SolidCraft 98 in a terminal: install, for Windows. In PowerShell:
#
#   irm https://raykholo.github.io/solidcraft98/install.ps1 | iex
#
# To remove it:
#
#   $env:SC98_UNINSTALL = 1; irm https://raykholo.github.io/solidcraft98/install.ps1 | iex
#
# Downloads the newest release's terminal edition, checks it against the
# release's SHA-256 sums, puts it in %LOCALAPPDATA%\SolidCraft98 and adds that
# folder to your own PATH. No administrator rights. Nothing else is touched.
#
# Settings, for the curious: $env:SC98_VERSION = "1.3.1" for a particular
# release; $env:SC98_HOME for another folder; $env:SC98_ASSETS = "<folder>" to
# use downloads already in that folder instead of fetching them.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $repo = 'raykholo/solidcraft98'
    $dest = if ($env:SC98_HOME) { $env:SC98_HOME } else { Join-Path $env:LOCALAPPDATA 'SolidCraft98' }

    function Fail($msg) { throw "SolidCraft 98 setup: $msg" }

    function Set-UserPath([string] $add, [string] $remove) {
        $old = [Environment]::GetEnvironmentVariable('Path', 'User')
        $parts = @(); if ($old) { $parts = $old -split ';' | Where-Object { $_ -and $_ -ne $remove -and $_ -ne $add } }
        if ($add) { $parts += $add }
        [Environment]::SetEnvironmentVariable('Path', ($parts -join ';'), 'User')
    }

    if ($env:SC98_UNINSTALL) {
        if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
        Set-UserPath $null $dest
        Write-Host 'SolidCraft 98 has been removed. Your parts (.sc98 files) were not touched.'
        return
    }

    # ---- which computer is this? ----
    $osArch = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $osArch = $env:PROCESSOR_ARCHITEW6432 }
    switch ($osArch) {
        'AMD64' { $note = '' }
        'ARM64' { $note = ' (the x86_64 one: Windows on Arm runs it)' }
        default { Fail "there's no SolidCraft 98 terminal edition for $osArch Windows (only 64-bit)." }
    }

    # ---- which release ----
    if ($env:SC98_VERSION) {
        $version = $env:SC98_VERSION.TrimStart('v')
    } elseif ($env:SC98_ASSETS) {
        $f = Get-ChildItem $env:SC98_ASSETS -Filter 'SolidCraft98-Terminal-*-Windows-x86_64.zip' | Select-Object -First 1
        if (-not $f) { Fail "no Windows download in $env:SC98_ASSETS." }
        $version = $f.Name -replace '^SolidCraft98-Terminal-(.*)-Windows-x86_64\.zip$', '$1'
    } else {
        # github.com/<repo>/releases/latest redirects to .../tag/v<version>. Read the
        # redirect rather than ask the GitHub API, which allows a network address only
        # 60 questions an hour (an office or school shares one address).
        try {
            $req = [Net.HttpWebRequest]::Create("https://github.com/$repo/releases/latest")
            $req.Method = 'HEAD'; $req.AllowAutoRedirect = $false; $req.UserAgent = 'sc98-install'
            $resp = $req.GetResponse(); $where = $resp.Headers['Location']; $resp.Close()
        } catch { Fail "couldn't reach GitHub to find the newest release ($($_.Exception.Message))." }
        if ($where -notmatch '/releases/tag/v([^/?#]+)$') { Fail "couldn't find the newest release (GitHub said: $where)." }
        $version = $Matches[1]
    }
    $asset = "SolidCraft98-Terminal-$version-Windows-x86_64.zip"
    $base = "https://github.com/$repo/releases/download/v$version"

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("sc98-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $tmp | Out-Null
    try {
        Write-Host "SolidCraft 98 $version for Windows$note"
        if ($env:SC98_ASSETS) {
            Copy-Item (Join-Path $env:SC98_ASSETS $asset), (Join-Path $env:SC98_ASSETS 'SHA256SUMS-terminal.txt') $tmp
        } else {
            Write-Host "Downloading $asset..."
            try { Invoke-WebRequest "$base/$asset" -OutFile (Join-Path $tmp $asset) -UseBasicParsing }
            catch { Fail "there's no $asset in release $version." }
            try { Invoke-WebRequest "$base/SHA256SUMS-terminal.txt" -OutFile (Join-Path $tmp 'SHA256SUMS-terminal.txt') -UseBasicParsing }
            catch { Fail "release $version has no SHA256SUMS-terminal.txt." }
        }

        $want = Get-Content (Join-Path $tmp 'SHA256SUMS-terminal.txt') |
            ForEach-Object { $p = $_ -split '\s+\*?'; if ($p[1] -eq $asset) { $p[0] } } | Select-Object -First 1
        if (-not $want) { Fail "$asset isn't listed in SHA256SUMS-terminal.txt." }
        $got = (Get-FileHash (Join-Path $tmp $asset) -Algorithm SHA256).Hash
        if ($got -ne $want) { Fail "the download doesn't match its SHA-256 sum. Nothing was installed. Try again later." }
        Write-Host 'Checked: SHA-256 matches.'

        Expand-Archive (Join-Path $tmp $asset) (Join-Path $tmp 'x') -Force
        $src = Join-Path $tmp "x\SolidCraft98-Terminal-$version-Windows-x86_64"
        $exe = Join-Path $src 'sc98.exe'
        if (-not (Test-Path $exe)) { Fail "the download doesn't have sc98.exe in it." }
        & $exe --help | Out-Null
        if ($LASTEXITCODE -ne 0) { Fail "sc98.exe won't start on this computer." }

        if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
        New-Item -ItemType Directory (Split-Path $dest) -Force | Out-Null
        Move-Item $src $dest
    } finally {
        Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    }

    Set-UserPath $dest $null
    if (-not (($env:Path -split ';') -contains $dest)) { $env:Path = "$env:Path;$dest" }

    Write-Host ''
    Write-Host "Installed in $dest"
    Write-Host ''
    Write-Host 'Run it:            sc98'
    Write-Host 'A new part:        sc98 --new'
    Write-Host 'The keys:          sc98 --help'
    Write-Host "A sample:          cd `"$dest\Samples`"; sc98 `"Mounting Plate.sc98`""
    Write-Host '                   (it opens and saves parts in the folder you start it in)'
    Write-Host ''
    Write-Host 'Use Windows Terminal for the colours. Make the window big and the font small:'
    Write-Host '320 x 120 characters shows every pixel. Other windows see sc98 once they are reopened.'
    Write-Host 'To remove it:      $env:SC98_UNINSTALL = 1; irm https://raykholo.github.io/solidcraft98/install.ps1 | iex'
}
