#Requires -Version 7.0
<#
.SYNOPSIS
    Build and serve this GitHub Pages (Jekyll) site locally.

.DESCRIPTION
    Cross-platform launcher for Windows, Linux and macOS. Requires PowerShell 7+
    (pwsh). Windows PowerShell 5.1 is not supported.

    The script will:
      1. Verify Ruby (3.0+ required, 3.2-3.3 recommended) and print install
         instructions with reference links when it is missing or too old.
      2. Make sure Bundler is available and install the exact version pinned by
         Gemfile.lock (BUNDLED WITH) when it is not present.
      3. Install all gem dependencies into ./vendor/bundle (no sudo, no global
         pollution). System-level packages are never installed automatically.
      4. Run `bundle exec jekyll serve`.

.PARAMETER JekyllArgs
    Any remaining argument is forwarded to `jekyll serve`, for example
    --port 4001, --host 0.0.0.0 or --drafts.

.EXAMPLE
    pwsh ./scripts/serve.ps1

.EXAMPLE
    pwsh ./scripts/serve.ps1 --port 4001

.EXAMPLE
    pwsh ./scripts/serve.ps1 --check
    Validate the environment and install dependencies only; do not start the server.

.NOTES
    Behind a proxy, set the standard variables before running:
      $env:HTTPS_PROXY = 'http://127.0.0.1:10808'
      $env:HTTP_PROXY  = 'http://127.0.0.1:10808'
#>

$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir
Set-Location -LiteralPath $ProjectRoot

# ---------- Output helpers ----------
function Write-Info { param([string] $Message) Write-Host "[INFO] $Message" -ForegroundColor Cyan }
function Write-Ok { param([string] $Message) Write-Host "[ OK ] $Message" -ForegroundColor Green }
function Write-Warn { param([string] $Message) Write-Host "[WARN] $Message" -ForegroundColor Yellow }
function Write-Err { param([string] $Message) Write-Host "[FAIL] $Message" -ForegroundColor Red }

function Get-PlatformName {
    if ($IsWindows) { return 'Windows' }
    if ($IsMacOS) { return 'macOS' }
    return 'Linux'
}

function Get-LinuxDistributionId {
    $releaseFile = '/etc/os-release'
    if (-not (Test-Path -LiteralPath $releaseFile)) { return '' }
    foreach ($line in Get-Content -LiteralPath $releaseFile) {
        if ($line -match '^ID=(.+)$') { return $Matches[1].Trim('"') }
    }
    return ''
}

function Show-RubyInstallHelp {
    $platform = Get-PlatformName

    Write-Host ''
    Write-Err 'Ruby 3.0+ is required (3.2 or 3.3 recommended).'
    Write-Host ''

    switch ($platform) {
        'Windows' {
            Write-Host @'
Windows installation options (pick one):

  1) winget (built into Windows 10 1809+ / Windows 11)
       winget install --id RubyInstallerTeam.RubyWithDevKit.3.3 -e

  2) RubyInstaller (download the build that includes DevKit)
       https://rubyinstaller.org/downloads/
     On the last screen of the installer, run "ridk install" and choose
     "3 - MSYS2 and MINGW development toolchain".

  3) Chocolatey
       choco install ruby -y

After installing, close and reopen your terminal, then verify with: ruby -v
'@
        }
        'macOS' {
            Write-Host @'
macOS installation options (pick one):

  1) Homebrew
       brew install ruby
     The Ruby bundled with macOS (/usr/bin/ruby) is too old, so put the
     Homebrew one first on PATH:
       export PATH="$(brew --prefix ruby)/bin:$PATH"

  2) rbenv
       brew install rbenv ruby-build
       rbenv install 3.3.6
       rbenv global 3.3.6
'@
        }
        default {
            $distro = Get-LinuxDistributionId
            if ($distro) { Write-Host "Detected distribution: $distro" } else { Write-Host 'Detected distribution: unknown' }
            Write-Host ''

            $suggested = switch -Wildcard ($distro) {
                'ubuntu*' { 'sudo apt update && sudo apt install -y ruby-full build-essential zlib1g-dev' }
                'debian*' { 'sudo apt update && sudo apt install -y ruby-full build-essential zlib1g-dev' }
                'linuxmint*' { 'sudo apt update && sudo apt install -y ruby-full build-essential zlib1g-dev' }
                'pop*' { 'sudo apt update && sudo apt install -y ruby-full build-essential zlib1g-dev' }
                'raspbian*' { 'sudo apt update && sudo apt install -y ruby-full build-essential zlib1g-dev' }
                'fedora*' { 'sudo dnf install -y ruby ruby-devel make gcc gcc-c++ zlib-devel' }
                'rhel*' { 'sudo dnf install -y ruby ruby-devel make gcc gcc-c++ zlib-devel' }
                'centos*' { 'sudo dnf install -y ruby ruby-devel make gcc gcc-c++ zlib-devel' }
                'rocky*' { 'sudo dnf install -y ruby ruby-devel make gcc gcc-c++ zlib-devel' }
                'almalinux*' { 'sudo dnf install -y ruby ruby-devel make gcc gcc-c++ zlib-devel' }
                'arch*' { 'sudo pacman -S --needed ruby base-devel' }
                'manjaro*' { 'sudo pacman -S --needed ruby base-devel' }
                'opensuse*' { 'sudo zypper install -y ruby ruby-devel make gcc gcc-c++ libopenssl-devel' }
                'sles*' { 'sudo zypper install -y ruby ruby-devel make gcc gcc-c++ libopenssl-devel' }
                default { $null }
            }

            if ($suggested) {
                Write-Host 'Suggested command for your distribution:'
                Write-Host "  $suggested"
            }
            else {
                Write-Host 'Install Ruby with your package manager, for example:'
                Write-Host '  Debian/Ubuntu : sudo apt install -y ruby-full build-essential zlib1g-dev'
                Write-Host '  Fedora/RHEL   : sudo dnf install -y ruby ruby-devel make gcc gcc-c++ zlib-devel'
                Write-Host '  Arch          : sudo pacman -S --needed ruby base-devel'
            }

            Write-Host ''
            Write-Host 'Alternative, without touching the system Ruby:'
            Write-Host '  rbenv      : https://github.com/rbenv/rbenv'
            Write-Host '  ruby-build : https://github.com/rbenv/ruby-build'
        }
    }

    Write-Host ''
    Write-Host 'Official installation guide: https://www.ruby-lang.org/en/documentation/installation/'
    Write-Host 'Reopen your terminal after installing, then run this script again.'
    Write-Host ''
}

function Add-UserGemBinToPath {
    $userGemDir = (& ruby -e 'print Gem.user_dir') 2>$null
    if ($userGemDir) {
        $userGemBin = Join-Path $userGemDir 'bin'
        if (Test-Path -LiteralPath $userGemBin) {
            $env:Path = "$userGemBin" + [System.IO.Path]::PathSeparator + $env:Path
            Write-Warn "Added $userGemBin to PATH for this session."
        }
    }
}

function Install-Bundler {
    param([string] $Version)

    if ($Version) {
        Write-Info "Installing Bundler $Version (pinned by Gemfile.lock)..."
        & gem install bundler -v $Version --no-document
    }
    else {
        Write-Info 'Installing Bundler (gem install bundler)...'
        & gem install bundler --no-document
    }

    if ($LASTEXITCODE -eq 0) {
        Write-Ok 'Bundler installed.'
        return $true
    }

    Write-Warn 'Writing to the system gem directory failed, retrying with --user-install.'
    if ($Version) {
        & gem install bundler -v $Version --no-document --user-install
    }
    else {
        & gem install bundler --no-document --user-install
    }

    if ($LASTEXITCODE -ne 0) {
        return $false
    }

    Add-UserGemBinToPath
    $hint = if ($Version) { "gem install bundler -v $Version" } else { 'gem install bundler' }
    Write-Ok 'Bundler installed into the user gem directory.'
    Write-Warn 'To use bundle from a new terminal, add the user gem bin directory to PATH (see above).'
    Write-Host "  Manual command if needed: $hint"
    return $true
}

function Get-RequiredBundlerVersion {
    $lockFile = Join-Path $ProjectRoot 'Gemfile.lock'
    if (-not (Test-Path -LiteralPath $lockFile)) {
        return $null
    }
    $lines = @(Get-Content -LiteralPath $lockFile)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^BUNDLED WITH\s*$' -and ($i + 1) -lt $lines.Count) {
            return $lines[$i + 1].Trim()
        }
    }
    return $null
}

# ---------- 0. Make sure we are in the repository root ----------
if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot 'Gemfile'))) {
    Write-Err "Gemfile not found in $ProjectRoot. Keep this script inside the repository's scripts folder."
    exit 1
}

# ---------- 1. Ruby ----------
if (-not (Get-Command ruby -ErrorAction SilentlyContinue)) {
    Write-Err 'Ruby was not found on PATH.'
    Show-RubyInstallHelp
    exit 1
}

$rubyVersionText = (& ruby -e 'print RUBY_VERSION') 2>$null
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($rubyVersionText)) {
    Write-Err 'Unable to read the Ruby version. The Ruby installation looks broken.'
    Show-RubyInstallHelp
    exit 1
}

$rubyVersionText = $rubyVersionText.Trim()
Write-Info "Ruby $rubyVersionText detected."

$rubyVersion = $null
if ([version]::TryParse($rubyVersionText, [ref] $rubyVersion)) {
    if ($rubyVersion -lt [version]'3.0') {
        Write-Err "Ruby $rubyVersionText is too old."
        Show-RubyInstallHelp
        exit 1
    }
    if ($rubyVersion -ge [version]'3.4') {
        Write-Warn "Ruby $rubyVersionText is newer than what github-pages 232 was tested with."
        Write-Warn 'If gem installation fails, try Ruby 3.2 or 3.3 instead.'
    }
}
else {
    Write-Warn "Could not parse the Ruby version '$rubyVersionText'; continuing anyway."
}

# ---------- 2. Bundler ----------
if (-not (Get-Command bundle -ErrorAction SilentlyContinue)) {
    if (-not (Install-Bundler)) {
        Write-Err 'Bundler installation failed. Run it manually: gem install bundler'
        Write-Host 'Bundler documentation: https://bundler.io/'
        exit 1
    }
}

# Bundler 4 switches to the exact version recorded in Gemfile.lock (BUNDLED WITH),
# so that version must be installed or bundler aborts and asks to install it.
$requiredBundler = Get-RequiredBundlerVersion
if ($requiredBundler) {
    $installedMarker = ((& gem list -i bundler -v $requiredBundler 2>$null) -join ' ')
    if ($installedMarker -notmatch '\btrue\b') {
        if (-not (Install-Bundler -Version $requiredBundler)) {
            Write-Err "Bundler $requiredBundler installation failed. Run it manually:"
            Write-Host "  gem install bundler -v $requiredBundler"
            exit 1
        }
    }
}

# ---------- 3. Gem dependencies ----------
# Install into ./vendor/bundle so no system permissions are needed.
& bundle config set --local path vendor/bundle | Out-Null

Write-Info 'Checking gem dependencies (the first run downloads a lot of gems)...'
& bundle check | Out-Null

if ($LASTEXITCODE -ne 0) {
    & bundle install
    if ($LASTEXITCODE -ne 0) {
        Write-Err 'Gem installation failed. Check the messages above and your network connection.'
        Write-Host 'Native extensions: install build tools (build-essential / ruby-dev on Linux,'
        Write-Host 'RubyInstaller DevKit or MSYS2 on Windows).'
        Write-Host 'Platform mismatch: try `bundle lock --add-platform ruby x86_64-linux` (or the current platform).'
        Write-Host 'Proxy: set $env:HTTPS_PROXY and $env:HTTP_PROXY, plus $env:NO_PROXY for internal hosts.'
        Write-Host 'Troubleshooting: https://bundler.io/guides/troubleshooting.html'
        exit 1
    }
    Write-Ok 'Gem dependencies installed.'
}
else {
    Write-Ok 'Gem dependencies are already satisfied.'
}

# ---------- 4. Start the server ----------
$JekyllArgs = @()
if ($null -ne $args -and $args.Count -gt 0) {
    $JekyllArgs = @($args)
}

$checkOnly = $false
if ($JekyllArgs.Count -gt 0 -and $JekyllArgs[0] -eq '--check') {
    $checkOnly = $true
    $JekyllArgs = @($JekyllArgs | Select-Object -Skip 1)
}

if ($checkOnly) {
    Write-Ok 'Environment check finished (server not started).'
    exit 0
}

$serveArgs = @('exec', 'jekyll', 'serve')
$joinedArgs = $JekyllArgs -join ' '

# Defaults are only added when the caller did not pass the same flag.
if ($joinedArgs -notmatch '(^|\s)--host(\s|=|$)') {
    $serveArgs += @('--host', '127.0.0.1')
}
if ($joinedArgs -notmatch '(^|\s)--port(\s|=|$)') {
    $serveArgs += @('--port', '4000')
}
if ($joinedArgs -notmatch '(^|\s)--(no-)?livereload(\s|=|$)') {
    $serveArgs += '--livereload'
}
if ($JekyllArgs.Count -gt 0) {
    $serveArgs += $JekyllArgs
}

# Work out the URL that Jekyll will actually listen on, for the preview hint.
$previewHost = '127.0.0.1'
$previewPort = '4000'
for ($i = 0; $i -lt $serveArgs.Count; $i++) {
    $value = $serveArgs[$i]
    if ($value -eq '--host' -and ($i + 1) -lt $serveArgs.Count) { $previewHost = $serveArgs[$i + 1] }
    elseif ($value -match '^--host=(.+)$') { $previewHost = $Matches[1] }
    elseif ($value -eq '--port' -and ($i + 1) -lt $serveArgs.Count) { $previewPort = $serveArgs[$i + 1] }
    elseif ($value -match '^--port=(.+)$') { $previewPort = $Matches[1] }
}
if ($previewHost -eq '0.0.0.0') { $previewHost = 'localhost' }

Write-Info ('Starting Jekyll: bundle ' + ($serveArgs -join ' '))
Write-Info "Preview: http://${previewHost}:$previewPort  (press Ctrl+C to stop)"

& bundle @serveArgs
$exitCode = $LASTEXITCODE
if ($exitCode -ne 0) {
    Write-Err "Jekyll exited with code $exitCode."
}
exit $exitCode
