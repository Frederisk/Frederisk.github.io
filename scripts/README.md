# Local development script

`serve.ps1` builds and serves this GitHub Pages (Jekyll) site locally.

The file lives in an excluded folder: `scripts/` is listed under `exclude` in
`_config.yml`, so nothing here is compiled into `_site/` or published to GitHub Pages.

## Requirements

- PowerShell 7+ (`pwsh`) on Windows, Linux or macOS. Windows PowerShell 5.1 is not supported.
- Ruby 3.0 or newer (3.2 or 3.3 recommended), installed at the system level.
- Network access on the first run (gems and the `jekyll-remote-theme` remote theme).

## Usage

```powershell
pwsh ./scripts/serve.ps1                     # http://127.0.0.1:4000 with live reload
pwsh ./scripts/serve.ps1 --port 4001         # any extra argument goes to `jekyll serve`
pwsh ./scripts/serve.ps1 --host 0.0.0.0      # reachable from other devices on the LAN
pwsh ./scripts/serve.ps1 --check             # validate the environment only
```

Press `Ctrl+C` to stop the server.

## What the script does

1. Checks Ruby. When it is missing or too old it prints platform-specific install
   instructions and official links, then exits. Nothing system-level is installed
   automatically.
2. Ensures Bundler exists, and installs the exact version pinned by
   `Gemfile.lock` (`BUNDLED WITH`) if it is not present. If the system gem
   directory is not writable it falls back to `--user-install`.
3. Sets `bundle config set --local path vendor/bundle` and runs `bundle install`,
   so all gem dependencies are installed inside the repository (ignored by git).
4. Runs `bundle exec jekyll serve --host 127.0.0.1 --port 4000 --livereload`.

## Installing Ruby

| Platform | Command |
| --- | --- |
| Windows | `winget install --id RubyInstallerTeam.RubyWithDevKit.3.3 -e`, or <https://rubyinstaller.org/downloads/> (run `ridk install`, option 3) |
| macOS | `brew install ruby`, or `brew install rbenv ruby-build && rbenv install 3.3.6` |
| Debian / Ubuntu | `sudo apt install ruby-full build-essential zlib1g-dev` |
| Fedora / RHEL | `sudo dnf install ruby ruby-devel make gcc gcc-c++ zlib-devel` |
| Arch | `sudo pacman -S ruby base-devel` |

Official guide: <https://www.ruby-lang.org/en/documentation/installation/>

## Behind a proxy

Bundler honours the standard environment variables:

```powershell
$env:HTTPS_PROXY = 'http://127.0.0.1:10808'
$env:HTTP_PROXY  = 'http://127.0.0.1:10808'
$env:NO_PROXY    = 'localhost,127.0.0.1'
pwsh ./scripts/serve.ps1
```

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `bundle` not found | Reopen the terminal so `PATH` is reloaded, or run `gem install bundler` |
| Bundler version mismatch | `gem install bundler -v <version from BUNDLED WITH>` |
| Native extension build fails | Linux: `build-essential` + `ruby-dev`/`ruby-devel`; Windows: `ridk install` (option 3) |
| `Gemfile.lock` platform changes on first Linux run | Expected: Bundler adds the local platform. Commit it or discard the change |
| Port 4000 already in use | `--port 4001` |
| Remote theme download fails | Check GitHub connectivity and proxy settings |
