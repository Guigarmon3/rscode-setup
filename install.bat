@echo off
setlocal EnableExtensions
chcp 65001 >nul
title RSCode Setup

set "SELF=%~f0"
set "PSFILE=%TEMP%\rscode-setup-%RANDOM%-%RANDOM%.ps1"

powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:SELF); $m='#__RSCODE_PS__'; $i=$t.LastIndexOf($m); if($i -lt 0){exit 1}; [IO.File]::WriteAllText($env:PSFILE, $t.Substring($i + $m.Length), (New-Object System.Text.UTF8Encoding($true)))"
if errorlevel 1 (
    echo No se pudo preparar PowerShell.
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%"
set "RC=%ERRORLEVEL%"
del "%PSFILE%" >nul 2>&1

echo.
if not "%RC%"=="0" (
    echo Hubo un error. Codigo: %RC%
) else (
    echo Instalacion completada.
)
pause
exit /b %RC%

#__RSCODE_PS__
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}
function Write-Ok([string]$Message) {
    Write-Host "    OK  $Message" -ForegroundColor Green
}
function Write-Warn([string]$Message) {
    Write-Host "    !   $Message" -ForegroundColor Yellow
}
function Get-LatestRelease([string]$Repo) {
    $headers = @{ 'User-Agent' = 'rscode-setup'; 'Accept' = 'application/vnd.github+json' }
    Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers
}
function Download-File([string]$Url, [string]$Dest) {
    $wc = New-Object System.Net.WebClient
    $wc.Headers.Add('User-Agent', 'rscode-setup')
    $wc.DownloadFile($Url, $Dest)
}
function Write-ConfigFile([string]$Path, [string]$Content) {
    if (Test-Path -LiteralPath $Path) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $bak = "$Path.bak.$stamp"
        Copy-Item -LiteralPath $Path -Destination $bak -Force
        Write-Ok "Copia de seguridad: $bak"
    }
    [IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

$homeDir = $env:USERPROFILE
if (-not $homeDir) { $homeDir = [Environment]::GetFolderPath('UserProfile') }
$appDir = Join-Path $env:LOCALAPPDATA 'Programs\RSCode'
$binDir = Join-Path $appDir 'bin'
$userDataDir = Join-Path $homeDir '.rscode'
$userDir = Join-Path $userDataDir 'User'

$tmp = Join-Path $env:TEMP ("rscode-setup-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

try {
    Write-Host ""
    Write-Host "RSCode Setup - instalacion sin administrador en $homeDir" -ForegroundColor Cyan

    if (Get-Process -Name 'rscode' -ErrorAction SilentlyContinue) {
        throw "Cierra RSCode antes de ejecutar el instalador."
    }

    # ------------------------------------------------------------------
    # 1. RSCode
    # ------------------------------------------------------------------
    Write-Step "Buscando la ultima version de RSCode..."
    $rel = Get-LatestRelease 'rokartur/rscode'
    $asset = $rel.assets | Where-Object { $_.name -match 'win32-x64\.zip$' } | Select-Object -First 1
    if (-not $asset) { throw "No se encontro el paquete win32-x64 de RSCode." }
    Write-Ok $asset.name

    Write-Step "Descargando RSCode (~170 MB, puede tardar un poco)..."
    $zip = Join-Path $tmp 'rscode-win.zip'
    Download-File $asset.browser_download_url $zip

    Write-Step "Instalando RSCode en $appDir ..."
    $extract = Join-Path $tmp 'extract'
    Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force
    if (Test-Path -LiteralPath $appDir) {
        Remove-Item -LiteralPath $appDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $appDir -Parent) | Out-Null
    if (Test-Path -LiteralPath (Join-Path $extract 'rscode.exe')) {
        Move-Item -LiteralPath $extract -Destination $appDir
    } else {
        $inner = Get-ChildItem -LiteralPath $extract -Directory | Select-Object -First 1
        if ($inner -and (Test-Path -LiteralPath (Join-Path $inner.FullName 'rscode.exe'))) {
            Move-Item -LiteralPath $inner.FullName -Destination $appDir
        } else {
            throw "El paquete descargado no tiene la estructura esperada."
        }
    }

    $rscodeExe = Join-Path $appDir 'rscode.exe'
    $rscodeCmd = Join-Path $appDir 'bin\rscode.cmd'
    if (-not (Test-Path -LiteralPath $rscodeExe)) { throw "No se encontro rscode.exe tras la instalacion." }
    Write-Ok "RSCode instalado"

    # PATH de usuario (sin admin)
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $userPath) { $userPath = '' }
    $parts = @($userPath -split ';' | Where-Object { $_ -ne '' })
    if ($parts -notcontains $binDir) {
        [Environment]::SetEnvironmentVariable('Path', (($parts + $binDir) -join ';'), 'User')
    }
    $env:Path = "$binDir;$env:Path"

    # Acceso directo en el menu Inicio
    try {
        $startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
        New-Item -ItemType Directory -Force -Path $startMenu | Out-Null
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Join-Path $startMenu 'RSCode.lnk'))
        $lnk.TargetPath = $rscodeExe
        $lnk.WorkingDirectory = $appDir
        $lnk.IconLocation = "$rscodeExe,0"
        $lnk.Description = 'RSCode'
        $lnk.Save()
        Write-Ok "Acceso directo en el menu Inicio"
    } catch {
        Write-Warn "No se pudo crear el acceso directo: $($_.Exception.Message)"
    }

    # ------------------------------------------------------------------
    # 2. Fuente Fira Code (por usuario, sin admin)
    # ------------------------------------------------------------------
    Write-Step "Instalando fuente Fira Code..."
    try {
        $fontRel = Get-LatestRelease 'tonsky/FiraCode'
        $fontAsset = $fontRel.assets | Where-Object { $_.name -match 'Fira_Code_.*\.zip$' } | Select-Object -First 1
        if (-not $fontAsset) { throw "No se encontro la release de Fira Code." }
        $fontZip = Join-Path $tmp 'fira.zip'
        Download-File $fontAsset.browser_download_url $fontZip
        $fontExtract = Join-Path $tmp 'fira'
        Expand-Archive -LiteralPath $fontZip -DestinationPath $fontExtract -Force

        $fontDest = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
        New-Item -ItemType Directory -Force -Path $fontDest | Out-Null
        $regPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
        if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }

        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class RSCodeFont {
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)]
    public static extern int AddFontResource(string lpFileName);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, IntPtr lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
"@

        $count = 0
        Get-ChildItem -LiteralPath $fontExtract -Recurse -Filter '*.ttf' | ForEach-Object {
            $dest = Join-Path $fontDest $_.Name
            Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
            $base = [IO.Path]::GetFileNameWithoutExtension($_.Name)
            New-ItemProperty -Path $regPath -Name "$base (TrueType)" -Value $dest -PropertyType String -Force | Out-Null
            [void][RSCodeFont]::AddFontResource($dest)
            $count++
        }
        $res = [UIntPtr]::Zero
        [void][RSCodeFont]::SendMessageTimeout([IntPtr]0xffff, 0x001D, [UIntPtr]::Zero, [IntPtr]::Zero, 0x0002, 1000, [ref]$res)
        if ($count -gt 0) { Write-Ok "Fira Code instalada ($count fuentes)" }
        else { Write-Warn "No se encontraron fuentes .ttf en el paquete." }
    } catch {
        Write-Warn "No se pudo instalar Fira Code: $($_.Exception.Message)"
    }

    # ------------------------------------------------------------------
    # 3. Ajustes, tema y atajos de RSCode
    # ------------------------------------------------------------------
    Write-Step "Aplicando ajustes (tema Gruvbox, Fira Code, zoom con Ctrl+rueda)..."
    New-Item -ItemType Directory -Force -Path $userDir | Out-Null

    $settings = @'
{
    "workbench.colorTheme": "Gruvbox Dark Soft",
    "terminal.integrated.fontFamily": "'Fira Code', monospace",
    "editor.fontLigatures": true,
    "explorer.confirmDelete": false,
    "terminal.integrated.fontLigatures.enabled": true,
    "terminal.integrated.fontSize": 14.0,
    "terminal.integrated.lineHeight": 1.2,
    "terminal.integrated.cursorStyle": "line",
    "terminal.integrated.cursorBlinking": true,
    "terminal.integrated.suggest.enabled": false,
    "terminal.integrated.shellIntegration.decorationsEnabled": "never",
    "terminal.integrated.enableMultiLinePasteWarning": "never",

    "code-runner.runInTerminal": true,
    "code-runner.saveFileBeforeRun": true,
    "code-runner.clearPreviousOutput": false,
    "code-runner.ignoreSelection": true,
    "code-runner.showExecutionMessage": false,
    "code-runner.executorMap": {
        "python": "python3 -u $fullFileName"
    },

    "workbench.colorCustomizations": {
        "terminalCursor.foreground": "#fe8019",
        "terminal.ansiBlack": "#000000",
        "terminal.ansiRed": "#ff0000",
        "terminal.ansiGreen": "#00ff00",
        "terminal.ansiYellow": "#ffff00",
        "terminal.ansiBlue": "#0066ff",
        "terminal.ansiMagenta": "#ff00ff",
        "terminal.ansiCyan": "#00ffff",
        "terminal.ansiWhite": "#ffffff",
        "terminal.ansiBrightBlack": "#808080",
        "outputView.background": "#1d2021"
    },

    "editor.tokenColorCustomizations": {
        "textMateRules": [
            {
                "scope": "code-runner.running token.info-token",
                "settings": { "foreground": "#fabd2f", "fontStyle": "bold" }
            },
            {
                "scope": "code-runner.running string",
                "settings": { "foreground": "#928374", "fontStyle": "italic" }
            },
            {
                "scope": "code-runner.done token.info-token",
                "settings": { "foreground": "#83a598", "fontStyle": "bold" }
            },
            {
                "scope": ["code-runner.done string", "code-runner.done constant.numeric"],
                "settings": { "foreground": "#928374" }
            },
            {
                "scope": "code-runner.done token.debug-token",
                "settings": { "foreground": "#b8bb26", "fontStyle": "bold" }
            },
            {
                "scope": "code-runner.done token.error-token",
                "settings": { "foreground": "#fb4934", "fontStyle": "bold" }
            }
        ]
    },

    "editor.minimap.enabled": false,
    "python.createEnvironment.trigger": "off",
    "editor.fontFamily": "Fira Code",
    "terminal.integrated.stickyScroll.enabled": false,
    "terminal.integrated.mouseWheelZoom": true,
    "editor.mouseWheelZoom": true
    
}
'@
    Write-ConfigFile (Join-Path $userDir 'settings.json') $settings
    Write-Ok "settings.json"

    $keybindings = @'
// Place your key bindings in this file to override the defaults
[
    {
        "key": "ctrl+enter",
        "command": "code-runner.run",
        "when": "editorTextFocus && !editorReadonly && !notebookEditorFocused && !isCompositeNotebook"
    }
]
'@
    Write-ConfigFile (Join-Path $userDir 'keybindings.json') $keybindings
    Write-Ok "keybindings.json (Ctrl+Enter para ejecutar)"

    # ------------------------------------------------------------------
    # 4. Extensiones
    # ------------------------------------------------------------------
    Write-Step "Instalando extensiones de RSCode..."
    $extensions = @(
        'jdinhlife.gruvbox',
        'formulahendry.code-runner',
        'ms-python.python',
        'ms-python.debugpy',
        'ms-python.vscode-python-envs',
        'puzaricloud.sqlite-viewer-editor',
        'seyyedkhandon.firacode'
    )
    foreach ($ext in $extensions) {
        try {
            $out = & $rscodeCmd --install-extension $ext --force 2>&1
            if ($LASTEXITCODE -ne 0) { throw (($out | Out-String).Trim()) }
            Write-Ok $ext
        } catch {
            Write-Warn "No se pudo instalar $ext"
        }
    }

    Write-Host ""
    Write-Host "Listo. Abre una terminal nueva y ejecuta: rscode" -ForegroundColor Green
    Write-Host "Tambien puedes abrirlo desde el menu Inicio > RSCode."
    Write-Host "La primera vez que abras RSCode el tema Gruvbox ya estara puesto."
    Write-Host ""
} catch {
    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
exit 0
