# Neovim (VS Code-like setup) for Windows.
# Run in PowerShell:
#   irm https://raw.githubusercontent.com/DenissiusMaximus/dots-settings/master/windows/setup-nvim.ps1 | iex
#
# Installs: Neovim, WezTerm (terminal), PowerShell 7, Git, Node.js, .NET SDK, Python, ripgrep, fd,
# lazygit, LLVM (C compiler for syntax parsers), JetBrainsMono Nerd Font, tree-sitter CLI, Claude Code.
# Then puts the config into %LOCALAPPDATA%\nvim (the old one is kept as nvim.bak-<date>).

$ErrorActionPreference = 'Stop'
$repo = 'https://github.com/DenissiusMaximus/dots-settings.git'

function Step($t) { Write-Host "`n==> $t" -ForegroundColor Cyan }

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw 'winget is missing. Install "App Installer" from the Microsoft Store and run this again.'
}

Step 'Installing programs (winget)'
$packages = @(
    'Neovim.Neovim', 'wez.wezterm', 'Microsoft.PowerShell', 'Git.Git', 'OpenJS.NodeJS.LTS',
    'Microsoft.DotNet.SDK.10', 'Python.Python.3.13', 'BurntSushi.ripgrep.MSVC', 'sharkdp.fd',
    'JesseDuffield.lazygit', 'LLVM.LLVM', 'DEVCOM.JetBrainsMonoNerdFont'
)
foreach ($p in $packages) {
    Write-Host "  $p"
    winget install --id $p -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
}

# make the freshly installed tools visible in this window
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$llvm = 'C:\Program Files\LLVM\bin'
if (Test-Path $llvm) {
    if ($env:Path -notlike "*$llvm*") { $env:Path += ";$llvm" }
    # winget does not put LLVM on PATH, so clang would be missing in new windows
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($userPath -notlike "*$llvm*") {
        [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ";$llvm"), 'User')
    }
    [Environment]::SetEnvironmentVariable('CC', 'clang', 'User')   # used to build syntax parsers
    $env:CC = 'clang'
}

Step 'tree-sitter CLI (npm)'
npm install -g tree-sitter-cli | Out-Null

Step 'Claude Code (commit messages, F6)'
if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
    try { Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression } catch { Write-Warning "Claude Code was not installed: $_" }
}

Step 'Getting the config'
$src = Join-Path $env:TEMP 'dots-settings'
if (Test-Path $src) { Remove-Item $src -Recurse -Force }
git clone --depth 1 $repo $src

$dst = Join-Path $env:LOCALAPPDATA 'nvim'
if (Test-Path $dst) {
    $bak = "$dst.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
    Move-Item $dst $bak
    Write-Host "  old config moved to $bak"
}
Copy-Item (Join-Path $src 'config\nvim') $dst -Recurse
Write-Host "  config -> $dst"

$wez = Join-Path $HOME '.wezterm.lua'
if (Test-Path $wez) { Copy-Item $wez "$wez.bak-$(Get-Date -Format yyyyMMdd-HHmmss)" }
Copy-Item (Join-Path $src 'windows\wezterm.lua') $wez -Force
Write-Host "  WezTerm config -> $wez"

# Windows Terminal: Nerd Font by default, so icons are not shown as "?" when nvim is opened there
$wt = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
if (Test-Path $wt) {
    try {
        $j = Get-Content $wt -Raw | ConvertFrom-Json
        if (-not $j.profiles.defaults) { $j.profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([pscustomobject]@{}) -Force }
        $d = $j.profiles.defaults
        if (-not $d.font) { $d | Add-Member -NotePropertyName font -NotePropertyValue ([pscustomobject]@{}) -Force }
        if ($d.font.face -ne 'JetBrainsMono Nerd Font' -or -not $d.font.features) {
            Copy-Item $wt "$wt.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
            $d.font | Add-Member -NotePropertyName face -NotePropertyValue 'JetBrainsMono Nerd Font' -Force
            # no ligatures: != !== => -> stay as separate characters
            $d.font | Add-Member -NotePropertyName features -NotePropertyValue ([pscustomobject]@{ calt = 0; liga = 0; clig = 0 }) -Force
            # Ctrl+Tab / Ctrl+Shift+Tab / Ctrl+Shift+F go to nvim instead of Windows Terminal (tabs, its own search)
            $kb = @($j.keybindings | Where-Object { $_ -and $_.keys -notin 'ctrl+tab', 'ctrl+shift+tab', 'ctrl+shift+f' })
            $kb += [pscustomobject]@{ id = $null; keys = 'ctrl+tab' }
            $kb += [pscustomobject]@{ id = $null; keys = 'ctrl+shift+tab' }
            $kb += [pscustomobject]@{ id = $null; keys = 'ctrl+shift+f' }
            $j | Add-Member -NotePropertyName keybindings -NotePropertyValue $kb -Force
            $j | ConvertTo-Json -Depth 32 | Set-Content $wt -Encoding UTF8
            Write-Host '  Windows Terminal font -> JetBrainsMono Nerd Font'
        }
    } catch { Write-Warning "Windows Terminal font was not set: $_" }
}

Step 'Git: .nvim/ (review marks of nvim) is never committed'
# into the global excludes file: core.excludesFile if set, else git's default %XDG_CONFIG_HOME%\git\ignore
# or ~\.config\git\ignore. The line is added once.
$ignore = git config --global core.excludesFile
if (-not $ignore) {
    $base = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $HOME '.config' }
    $ignore = Join-Path $base 'git\ignore'
}
$ignore = $ignore -replace '^~', $HOME
New-Item -ItemType Directory -Force (Split-Path $ignore) | Out-Null
$lines = if (Test-Path $ignore) { @(Get-Content $ignore) } else { @() }
if ($lines -notcontains '.nvim/') {
    $raw = if (Test-Path $ignore) { [IO.File]::ReadAllText($ignore) } else { '' }
    $sep = if ($raw -and -not $raw.EndsWith("`n")) { "`n" } else { '' }
    [IO.File]::AppendAllText($ignore, $sep + ".nvim/`n")
}
Write-Host "  $ignore"

Step 'Installing Neovim plugins (takes a minute or two)'
nvim --headless '+Lazy! restore' '+qa'

Step 'Done'
Write-Host @'
Next:
  1. Open WezTerm (Start menu), go to a project folder and type:  nvim .
     The first start downloads language servers (C#, TS, Python, ...) - give it a minute.
  2. In nvim, once:  :Copilot auth      (GitHub Copilot suggestions)
  3. In WezTerm, once:  claude          (log in, for AI commit messages and F6)
  F1 in nvim - the cheat sheet.
'@
