#!/usr/bin/env bash
# =============================================================================
#  RSCode Setup para Linux (Linux Mint, Ubuntu, Debian y derivadas)
#
#  Instala TODO en tu carpeta de usuario:
#    - SIN sudo y SIN instalar paquetes del sistema
#    - Solo usa lo que Linux Mint ya trae: bash, curl/wget, tar y python3
#
#  Qué instala:
#    - RSCode (última versión oficial de rokartur/rscode)
#    - Tema Gruvbox Dark Soft
#    - Fuente Fira Code con ligaduras
#    - Zoom con Ctrl + rueda del ratón en el editor y en la terminal
#    - Extensiones: Gruvbox, Code Runner, Python, Debugpy, Python Envs,
#      SQLite Viewer y FiraCode
#    - Ajustes y atajos de teclado (Ctrl+Enter para ejecutar código)
#    - Terminal como la mía: Starship, eza, zoxide, direnv, fastfetch,
#      alias de git, banner de bienvenida y prompt con colores
#    - RSCode optimizado: perfil volátil (logs y estado) en RAM (/dev/shm)
#      con copia persistente en disco, igual que en mi PC
#
#  Uso:
#    bash install.sh                 # instala todo
#    bash install.sh --no-shell      # sin tocar la terminal (~/.bashrc, Starship...)
#    bash install.sh --no-extensions # sin descargar extensiones
#    bash install.sh --no-ram        # sin la optimización de perfil en RAM
# =============================================================================

set -Eeuo pipefail

RSCODE_REPO="rokartur/rscode"
APP_DIR="$HOME/.local/share/rscode"
BIN_DIR="$HOME/.local/bin"
DESKTOP_DIR="$HOME/.local/share/applications"
ICON_DIR="$HOME/.local/share/icons/hicolor/512x512/apps"

WITH_SHELL=1
WITH_EXTENSIONS=1
WITH_RAM=1

EXTENSIONS=(
    "jdinhlife.gruvbox"
    "formulahendry.code-runner"
    "ms-python.python"
    "ms-python.debugpy"
    "ms-python.vscode-python-envs"
    "puzaricloud.sqlite-viewer-editor"
    "seyyedkhandon.firacode"
)

RESET=$'\033[0m'
BOLD=$'\033[1m'
CYAN=$'\033[36m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[31m'

step() { printf '%s==>%s %s%s%s\n' "$CYAN" "$RESET" "$BOLD" "$*" "$RESET"; }
ok()   { printf '    %s✓%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() { printf '    %s!%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
die()  { printf '%serror:%s %s\n' "$RED" "$RESET" "$*" >&2; exit 1; }

usage() {
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
}

for arg in "$@"; do
    case "$arg" in
        --no-shell)       WITH_SHELL=0 ;;
        --no-extensions)  WITH_EXTENSIONS=0 ;;
        --no-ram)         WITH_RAM=0 ;;
        -h|--help)        usage; exit 0 ;;
        *)                die "Opción desconocida: $arg (usa --help)" ;;
    esac
done

# ----------------------------------------------------------------------------
#  Comprobaciones básicas
# ----------------------------------------------------------------------------
[ "$(id -u)" -eq 0 ] && die "No ejecutes este script con sudo ni como root. Todo se instala en tu usuario."
[ "$(uname -s)" = "Linux" ] || die "Este instalador es para Linux. En Windows usa install.bat."

case "$(uname -m)" in
    x86_64|amd64)  ARCH="x64";   TRIPLE="x86_64";  GOARCH="amd64"; FFARCH="amd64" ;;
    aarch64|arm64) ARCH="arm64"; TRIPLE="aarch64"; GOARCH="arm64"; FFARCH="aarch64" ;;
    *) die "Arquitectura no soportada: $(uname -m) (solo x64 y arm64)." ;;
esac

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    die "Hace falta curl o wget para descargar RSCode."
fi
command -v tar >/dev/null 2>&1 || die "Hace falta tar para extraer RSCode."

if command -v pgrep >/dev/null 2>&1 && pgrep -x rscode >/dev/null 2>&1; then
    die "Cierra RSCode antes de ejecutar el instalador."
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/rscode-setup.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

mkdir -p "$BIN_DIR" "$HOME/.local/share" "$DESKTOP_DIR" "$ICON_DIR" "$HOME/.config"

# ----------------------------------------------------------------------------
#  Utilidades de descarga
# ----------------------------------------------------------------------------
download() { # url destino
    local url="$1" dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 --connect-timeout 20 -o "$dest" "$url"
    else
        wget -q --tries=3 --timeout=20 -O "$dest" "$url"
    fi
}

fetch_text() { # url -> stdout
    local url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 --connect-timeout 20 "$url"
    else
        wget -q --tries=3 --timeout=20 -O - "$url"
    fi
}

release_json() { # repo
    fetch_text "https://api.github.com/repos/$1/releases/latest"
}

json_asset_url() { # json regex
    printf '%s' "$1" \
        | grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*"' \
        | sed 's/.*"\([^"]*\)"$/\1/' \
        | grep -E "$2" \
        | head -n 1 || true
}

unzip_to() { # zip destino
    local zip="$1" dest="$2"
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$zip" "$dest" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    z.extractall(sys.argv[2])
PY
    elif command -v unzip >/dev/null 2>&1; then
        unzip -q -o "$zip" -d "$dest"
    else
        die "No encontré python3 ni unzip para descomprimir $zip."
    fi
}

write_file() { # destino; contenido por stdin (hace copia de seguridad si existe)
    local dest="$1"
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        local bak="${dest}.bak.$(date +%Y%m%d-%H%M%S)"
        cp -a "$dest" "$bak" 2>/dev/null && ok "Copia de seguridad: $bak"
    fi
    mkdir -p "$(dirname "$dest")"
    cat > "$dest"
}

# ============================================================================
#  1b. Lanzadores (perfil volátil en RAM como en mi PC)
# ============================================================================
install_launchers() {
    if [ "$WITH_RAM" -eq 1 ]; then
        step "Instalando lanzadores con perfil en RAM (rscode-ram)..."

        write_file "$BIN_DIR/rscode-ram" <<'RSCODE_RAM_SCRIPT_EOF'
#!/usr/bin/env bash
# Mantiene en RAM las partes volátiles del perfil de RSCode (logs y estado)
# para evitar la latencia del disco, con copia persistente en disco.
# Instalado por RSCode Setup. No necesita permisos de administrador.
set -euo pipefail

REAL="$HOME/.rscode"
RAM="${RSCODE_RAM_DIR:-/dev/shm/rscode-ram}"
STORE="${XDG_DATA_HOME:-$HOME/.local/share}/rscode-ram-store"
HASH_FILE="$RAM/.state-hash"
ITEMS=("logs" "User/workspaceStorage" "User/globalStorage")

ensure_dirs() {
    mkdir -p "$RAM" "$STORE" "$REAL/User"
}

is_running() {
    pgrep -x rscode >/dev/null 2>&1
}

state_hash() {
    (
        cd "$RAM" 2>/dev/null || exit 0
        for rel in "${ITEMS[@]}"; do
            [ -d "$rel" ] || continue
            find "$rel" -type f -printf '%p %s %T@\n'
        done | LC_ALL=C sort
    ) | sha256sum | awk '{print $1}'
}

write_snapshot() {
    local tmp="$STORE.tmp.$$"
    local old="$STORE.old.$$"
    rm -rf "$tmp"
    mkdir -p "$tmp"
    for rel in "${ITEMS[@]}"; do
        [ -d "$RAM/$rel" ] || continue
        mkdir -p "$tmp/$(dirname "$rel")"
        cp -a "$RAM/$rel" "$tmp/$rel"
    done
    if is_running; then
        rm -rf "$tmp"
        return 1
    fi
    rm -rf "$old"
    if [ -e "$STORE" ]; then
        mv "$STORE" "$old"
    fi
    mv "$tmp" "$STORE"
    rm -rf "$old"
}

save_store() {
    is_running && return 0
    local h
    h="$(state_hash)"
    if [ -f "$HASH_FILE" ] && [ "$(cat "$HASH_FILE" 2>/dev/null || true)" = "$h" ]; then
        return 0
    fi
    is_running && return 0
    write_snapshot || return 0
    printf '%s\n' "$h" > "$HASH_FILE"
}

migrate_item() {
    local rel="$1"
    local live="$REAL/$rel"
    local ram="$RAM/$rel"
    local store="$STORE/$rel"

    mkdir -p "$(dirname "$live")" "$(dirname "$ram")" "$(dirname "$store")"

    if [ -d "$live" ] && [ ! -L "$live" ]; then
        # Primera vez: guardar copia persistente y mover el estado vivo a RAM.
        local tmp="$store.tmp.$$"
        rm -rf "$tmp"
        cp -a "$live" "$tmp"
        rm -rf "$store"
        mv "$tmp" "$store"
        rm -rf "$ram"
        cp -a "$store" "$ram"
        rm -rf "$live"
        ln -s "$ram" "$live"
    elif [ -L "$live" ]; then
        local target
        target="$(readlink "$live")"
        if [ "$target" != "$ram" ]; then
            rm -f "$live"
            ln -s "$ram" "$live"
        fi
        if [ ! -e "$ram" ]; then
            if [ -e "$store" ]; then
                cp -a "$store" "$ram"
            else
                mkdir -p "$ram"
            fi
        fi
    else
        if [ -e "$live" ]; then
            rm -rf "$live"
        fi
        if [ ! -e "$ram" ]; then
            if [ -e "$store" ]; then
                cp -a "$store" "$ram"
            else
                mkdir -p "$ram"
            fi
        fi
        ln -s "$ram" "$live"
    fi
}

cmd_init() {
    ensure_dirs
    for rel in "${ITEMS[@]}"; do
        migrate_item "$rel"
    done
    if [ ! -f "$HASH_FILE" ] && ! is_running; then
        if write_snapshot; then
            state_hash > "$HASH_FILE"
        fi
    fi
}

cmd_save() {
    [ -d "$RAM" ] || return 0
    save_store
}

cmd_watch() {
    cmd_init
    exec 9>"$RAM/.watch.lock"
    if ! flock -n 9; then
        exit 0
    fi
    trap 'save_store >/dev/null 2>&1 || true' EXIT
    trap 'exit 0' TERM INT HUP
    while true; do
        sleep 8
        save_store >/dev/null 2>&1 || true
    done
}

case "${1:-}" in
    init)    cmd_init ;;
    save)    cmd_save ;;
    watch)   cmd_watch ;;
    status)
        for rel in "${ITEMS[@]}"; do
            printf '%-28s ' "$rel"
            if [ -L "$REAL/$rel" ]; then
                printf '%s\n' "-> $(readlink "$REAL/$rel")"
            else
                printf '%s\n' "NO ES ENLACE"
            fi
        done
        printf 'store: %s\n' "$STORE"
        is_running && printf 'rscode: en ejecución\n' || printf 'rscode: detenido\n'
        ;;
    *)
        echo "Uso: $(basename "$0") {init|save|watch|status}" >&2
        exit 2
        ;;
esac
RSCODE_RAM_SCRIPT_EOF

        write_file "$BIN_DIR/rscode-gui" <<'RSCODE_GUI_EOF'
#!/usr/bin/env bash
# Lanzador de RSCode: perfil volátil en RAM, extensión/ajustes en disco.
# Sincroniza el estado a disco cuando se cierra la última ventana.
set -u

RAMCTL="$HOME/.local/bin/rscode-ram"
"$RAMCTL" init >/dev/null 2>&1 || true

"$HOME/.local/share/rscode/rscode" "$@"
rc=$?

if ! pgrep -x rscode >/dev/null 2>&1; then
    "$RAMCTL" save >/dev/null 2>&1 || true
fi
exit "$rc"
RSCODE_GUI_EOF

        write_file "$BIN_DIR/rscode" <<'RSCODE_CLI_EOF'
#!/usr/bin/env bash
# Wrapper del CLI de RSCode para asegurar que el perfil en RAM esté inicializado.
"$HOME/.local/bin/rscode-ram" init >/dev/null 2>&1 || true
exec "$HOME/.local/share/rscode/bin/rscode" "$@"
RSCODE_CLI_EOF

        chmod +x "$BIN_DIR/rscode-ram" "$BIN_DIR/rscode-gui" "$BIN_DIR/rscode"
        "$BIN_DIR/rscode-ram" init >/dev/null 2>&1 || true
        ok "rscode-ram y rscode-gui instalados (perfil en RAM + guardado en disco)"
        ok "Comando disponible en $BIN_DIR/rscode"
        GUI_EXEC="$BIN_DIR/rscode-gui"
    else
        if [ -e "$BIN_DIR/rscode" ] || [ -L "$BIN_DIR/rscode" ]; then
            if [ ! -L "$BIN_DIR/rscode" ] || [ "$(readlink "$BIN_DIR/rscode")" != "$APP_DIR/bin/rscode" ]; then
                mv "$BIN_DIR/rscode" "$BIN_DIR/rscode.bak.$(date +%Y%m%d-%H%M%S)"
            fi
        fi
        ln -sfn "$APP_DIR/bin/rscode" "$BIN_DIR/rscode"
        ok "Comando disponible en $BIN_DIR/rscode (sin optimización de RAM)"
        GUI_EXEC="$APP_DIR/rscode"
    fi
}

# ============================================================================
#  1. RSCode
# ============================================================================
install_rscode() {
    step "Buscando la última versión de RSCode..."
    local json url name
    json="$(release_json "$RSCODE_REPO")"
    url="$(json_asset_url "$json" "RSCode-.*-linux-${ARCH}\\.tar\\.gz$")"
    [ -n "$url" ] || die "No se encontró el paquete linux-${ARCH} en las releases de RSCode."
    name="${url##*/}"
    ok "Paquete: $name"

    step "Descargando RSCode (~160 MB, puede tardar un poco)..."
    download "$url" "$TMP/rscode.tar.gz"

    step "Extrayendo RSCode..."
    mkdir -p "$TMP/rscode"
    tar -xzf "$TMP/rscode.tar.gz" -C "$TMP/rscode"
    local src
    src="$(find "$TMP/rscode" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    [ -n "$src" ] && [ -x "$src/rscode" ] || die "El paquete de RSCode no tiene la estructura esperada."

    rm -rf "$APP_DIR.new"
    mv "$src" "$APP_DIR.new"
    rm -rf "$APP_DIR"
    mv "$APP_DIR.new" "$APP_DIR"
    ok "RSCode instalado en $APP_DIR"

    # Lanzadores: wrapper CLI + GUI (con perfil en RAM si WITH_RAM=1)
    local GUI_EXEC
    install_launchers

    # Icono
    if [ -f "$APP_DIR/rscode.png" ]; then
        cp -f "$APP_DIR/rscode.png" "$ICON_DIR/rscode.png" 2>/dev/null || true
    fi

    # Lanzador del menú de aplicaciones
    local icon="$APP_DIR/rscode.png"
    if [ -f "$APP_DIR/rscode.png" ]; then :; else icon="rscode"; fi
    cat > "$DESKTOP_DIR/com.rokartur.rscode.desktop" <<EOF
[Desktop Entry]
Name=RSCode
Comment=Code Editing. Redefined.
GenericName=Text Editor
Exec=$GUI_EXEC %F
Icon=$icon
Type=Application
StartupNotify=false
StartupWMClass=com.rokartur.rscode
Categories=TextEditor;Development;IDE;
MimeType=inode/directory;application/x-rscode-workspace;
Actions=new-empty-window;
Keywords=vscode;

[Desktop Action new-empty-window]
Name=New Empty Window
Exec=$GUI_EXEC --new-window %F
Icon=$icon
EOF

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true
    fi
    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
        gtk-update-icon-cache -q -t "$HOME/.local/share/icons/hicolor" >/dev/null 2>&1 || true
    fi

    local ver
    ver="$("$BIN_DIR/rscode" --version 2>/dev/null | head -n 1 || true)"
    [ -n "$ver" ] && ok "Versión: $ver"
}

# ============================================================================
#  2. Fuente Fira Code
# ============================================================================
install_fira_code() {
    step "Instalando fuente Fira Code..."
    local font_dir="$HOME/.local/share/fonts/FiraCode"
    mkdir -p "$font_dir" "$TMP/font"

    local json url
    json="$(release_json "tonsky/FiraCode")"
    url="$(json_asset_url "$json" "Fira_Code_.*\\.zip$")"
    [ -n "$url" ] || { warn "No se encontró la release de Fira Code."; return 1; }

    download "$url" "$TMP/fira.zip"
    unzip_to "$TMP/fira.zip" "$TMP/font"

    local n=0 f
    while IFS= read -r -d '' f; do
        cp -f "$f" "$font_dir/"
        n=$((n + 1))
    done < <(find "$TMP/font" -type f -iname '*.ttf' -print0)

    [ "$n" -gt 0 ] || { warn "No se encontraron archivos .ttf en el paquete de Fira Code."; return 1; }
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1 || true
    fi
    ok "Fira Code instalada ($n archivos en $font_dir)"
}

# ============================================================================
#  3. Ajustes, tema y atajos de RSCode
# ============================================================================
install_config() {
    step "Aplicando ajustes (tema Gruvbox, Fira Code, zoom con Ctrl+rueda)..."
    mkdir -p "$HOME/.rscode/User"

    write_file "$HOME/.rscode/User/settings.json" <<'RSCODE_SETTINGS_EOF'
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
RSCODE_SETTINGS_EOF
    ok "settings.json"

    write_file "$HOME/.rscode/User/keybindings.json" <<'RSCODE_KEYBINDINGS_EOF'
// Place your key bindings in this file to override the defaults
[
    {
        "key": "ctrl+enter",
        "command": "code-runner.run",
        "when": "editorTextFocus && !editorReadonly && !notebookEditorFocused && !isCompositeNotebook"
    }
]
RSCODE_KEYBINDINGS_EOF
    ok "keybindings.json (Ctrl+Enter para ejecutar)"
}

# ============================================================================
#  4. Extensiones
# ============================================================================
install_extensions() {
    step "Instalando extensiones de RSCode..."
    local rc="$BIN_DIR/rscode" ext log="$TMP/extension.log"
    for ext in "${EXTENSIONS[@]}"; do
        if "$rc" --install-extension "$ext" --force >"$log" 2>&1; then
            ok "$ext"
        else
            warn "No se pudo instalar $ext"
            tail -n 3 "$log" >&2 || true
        fi
    done
}

# ============================================================================
#  5. Terminal como la mía (sin sudo)
# ============================================================================
install_starship() {
    local url
    url="$(json_asset_url "$(release_json "starship/starship")" "starship-${TRIPLE}-unknown-linux-musl\\.tar\\.gz$")"
    [ -n "$url" ] || return 1
    download "$url" "$TMP/starship.tar.gz"
    rm -rf "$TMP/starship" && mkdir -p "$TMP/starship"
    tar -xzf "$TMP/starship.tar.gz" -C "$TMP/starship"
    local bin
    bin="$(find "$TMP/starship" -type f -name starship | head -n 1)"
    [ -n "$bin" ] || return 1
    install -m 755 "$bin" "$BIN_DIR/starship"
}

install_eza() {
    local url
    url="$(json_asset_url "$(release_json "eza-community/eza")" "eza_${TRIPLE}-unknown-linux-musl\\.tar\\.gz$")"
    [ -n "$url" ] || return 1
    download "$url" "$TMP/eza.tar.gz"
    rm -rf "$TMP/eza" && mkdir -p "$TMP/eza"
    tar -xzf "$TMP/eza.tar.gz" -C "$TMP/eza"
    local bin
    bin="$(find "$TMP/eza" -type f -name eza | head -n 1)"
    [ -n "$bin" ] || return 1
    install -m 755 "$bin" "$BIN_DIR/eza"
}

install_zoxide() {
    local url
    url="$(json_asset_url "$(release_json "ajeetdsouza/zoxide")" "zoxide-.*-${TRIPLE}-unknown-linux-musl\\.tar\\.gz$")"
    [ -n "$url" ] || return 1
    download "$url" "$TMP/zoxide.tar.gz"
    rm -rf "$TMP/zoxide" && mkdir -p "$TMP/zoxide"
    tar -xzf "$TMP/zoxide.tar.gz" -C "$TMP/zoxide"
    local bin
    bin="$(find "$TMP/zoxide" -type f -name zoxide | head -n 1)"
    [ -n "$bin" ] || return 1
    install -m 755 "$bin" "$BIN_DIR/zoxide"
}

install_direnv() {
    local url
    url="$(json_asset_url "$(release_json "direnv/direnv")" "direnv\\.linux-${GOARCH}$")"
    [ -n "$url" ] || return 1
    download "$url" "$TMP/direnv"
    install -m 755 "$TMP/direnv" "$BIN_DIR/direnv"
}

install_fastfetch() {
    local url
    url="$(json_asset_url "$(release_json "fastfetch-cli/fastfetch")" "fastfetch-linux-${FFARCH}\\.tar\\.gz$")"
    [ -n "$url" ] || return 1
    download "$url" "$TMP/fastfetch.tar.gz"
    rm -rf "$TMP/fastfetch" && mkdir -p "$TMP/fastfetch"
    tar -xzf "$TMP/fastfetch.tar.gz" -C "$TMP/fastfetch"
    local bin
    bin="$(find "$TMP/fastfetch" -type f -path '*/usr/bin/fastfetch' | head -n 1)"
    [ -n "$bin" ] || bin="$(find "$TMP/fastfetch" -type f -name fastfetch | head -n 1)"
    [ -n "$bin" ] || return 1
    install -m 755 "$bin" "$BIN_DIR/fastfetch"
}

ensure_tool() { # nombre función_instaladora
    local name="$1" fn="$2"
    if command -v "$name" >/dev/null 2>&1; then
        ok "$name ya está instalado"
        return 0
    fi
    if "$fn"; then
        ok "$name instalado en $BIN_DIR/$name"
    else
        warn "No se pudo instalar $name (opcional, se continúa)"
    fi
}

configure_shell() {
    step "Configurando terminal (Starship, eza, zoxide, direnv, fastfetch)..."

    # Binarios portables en ~/.local/bin (sin sudo, sin apt)
    ensure_tool starship install_starship
    ensure_tool eza install_eza
    ensure_tool zoxide install_zoxide
    ensure_tool direnv install_direnv
    ensure_tool fastfetch install_fastfetch

    step "Instalando configuración de Starship y ~/.bashrc..."
    write_file "${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml" <<'RSCODE_STARSHIP_EOF'
# version: 1.0.0

add_newline = false
continuation_prompt = "[▸▹ ](dimmed white)"

format = """($nix_shell$container$fill$git_metrics\n)$cmd_duration\
$hostname\
$localip\
$shlvl\
$shell\
$env_var\
$jobs\
$sudo\
$username\
$character"""

right_format = """
$singularity\
$kubernetes\
$directory\
$vcsh\
$fossil_branch\
$git_branch\
$git_commit\
$git_state\
$git_status\
$hg_branch\
$pijul_channel\
$docker_context\
$package\
$c\
$cmake\
$cobol\
$daml\
$dart\
$deno\
$dotnet\
$elixir\
$elm\
$erlang\
$fennel\
$golang\
$guix_shell\
$haskell\
$haxe\
$helm\
$java\
$julia\
$kotlin\
$gradle\
$lua\
$nim\
$nodejs\
$ocaml\
$opa\
$perl\
$php\
$pulumi\
$purescript\
$python\
$raku\
$rlang\
$red\
$ruby\
$rust\
$scala\
$solidity\
$swift\
$terraform\
$vlang\
$vagrant\
$zig\
$buf\
$conda\
$meson\
$spack\
$memory_usage\
$aws\
$gcloud\
$openstack\
$azure\
$crystal\
$custom\
$status\
$os\
$battery\
$time"""

[fill]
symbol = ' '

[character]
format = "$symbol "
success_symbol = "[◎](bold italic bright-yellow)"
error_symbol = "[○](italic purple)"
vimcmd_symbol = "[■](italic dimmed green)"
# not supported in zsh
vimcmd_replace_one_symbol = "◌"
vimcmd_replace_symbol = "□"
vimcmd_visual_symbol = "▼"

[env_var.VIMSHELL]
format = "[$env_value]($style)"
style = 'green italic'

[sudo]
format = "[$symbol]($style)"
style = "bold italic bright-purple"
symbol = "⋈┈"
disabled = false

[username]
style_user = "bright-yellow bold italic"
style_root = "purple bold italic"
format = "[⭘ $user]($style) "
disabled = false
show_always = false

[directory]
home_symbol = "⌂"
truncation_length = 2
truncation_symbol = "□ "
read_only = " ◈"
use_os_path_sep = true
style = "italic blue"
format = '[$path]($style)[$read_only]($read_only_style)'
repo_root_style = 'bold blue'
repo_root_format = '[$before_root_path]($before_repo_root_style)[$repo_root]($repo_root_style)[$path]($style)[$read_only]($read_only_style) [△](bold bright-blue)'

[cmd_duration]
min_time = 0
format = "[◄ $duration ](italic white)"

[jobs]
format = "[$symbol$number]($style) "
style = "white"
symbol = "[▶](blue italic)"

[localip]
ssh_only = true
format = " ◯[$localipv4](bold magenta)"
disabled = false

[time]
disabled = false
format = "[ $time]($style)"
time_format = "%R"
utc_time_offset = "local"
style = "italic dimmed white"

[battery]
format = "[ $percentage $symbol]($style)"
full_symbol = "█"
charging_symbol = "[↑](italic bold green)"
discharging_symbol = "↓"
unknown_symbol = "░"
empty_symbol = "▃"

[[battery.display]]
threshold = 20
style = "italic bold red"

[[battery.display]]
threshold = 60
style = "italic dimmed bright-purple"

[[battery.display]]
threshold = 70
style = "italic dimmed yellow"

[git_branch]
format = " [$branch(:$remote_branch)]($style)"
symbol = "[△](bold italic bright-blue)"
style = "italic bright-blue"
truncation_symbol = "⋯"
truncation_length = 11
ignore_branches = ["main", "master"]
only_attached = true

[git_metrics]
format = '([▴$added]($added_style))([▿$deleted]($deleted_style))'
added_style = 'italic dimmed green'
deleted_style = 'italic dimmed red'
ignore_submodules = true
disabled = false

[git_status]
style = "bold italic bright-blue"
format = "([⎪$ahead_behind$staged$modified$untracked$renamed$deleted$conflicted$stashed⎥]($style))"
conflicted = "[◪◦](italic bright-magenta)"
ahead = "[▴│[${count}](bold white)│](italic green)"
behind = "[▿│[${count}](bold white)│](italic red)"
diverged = "[◇ ▴┤[${ahead_count}](regular white)│▿┤[${behind_count}](regular white)│](italic bright-magenta)"
untracked = "[◌◦](italic bright-yellow)"
stashed = "[◃◈](italic white)"
modified = "[●◦](italic yellow)"
staged = "[▪┤[$count](bold white)│](italic bright-cyan)"
renamed = "[◎◦](italic bright-blue)"
deleted = "[✕](italic red)"

[deno]
format = " [deno](italic) [∫ $version](green bold)"
version_format = "${raw}"

[lua]
format = " [lua](italic) [${symbol}${version}]($style)"
version_format = "${raw}"
symbol = "⨀ "
style = "bold bright-yellow"

[nodejs]
format = " [node](italic) [◫ ($version)](bold bright-green)"
version_format = "${raw}"
detect_files = ["package-lock.json", "yarn.lock"]
detect_folders = ["node_modules"]
detect_extensions = []

[python]
format = " [py](italic) [${symbol}${version}]($style)"
symbol = "[⌉](bold bright-blue)⌊ "
version_format = "${raw}"
style = "bold bright-yellow"

[ruby]
format = " [rb](italic) [${symbol}${version}]($style)"
symbol = "◆ "
version_format = "${raw}"
style = "bold red"

[rust]
format = " [rs](italic) [$symbol$version]($style)"
symbol = "⊃ "
version_format = "${raw}"
style = "bold red"

[package]
format = " [pkg](italic dimmed) [$symbol$version]($style)"
version_format = "${raw}"
symbol = "◨ "
style = "dimmed yellow italic bold"

[swift]
format = " [sw](italic) [${symbol}${version}]($style)"
symbol = "◁ "
style = "bold bright-red"
version_format = "${raw}"

[aws]
disabled = true
format = " [aws](italic) [$symbol $profile $region]($style)"
style = "bold blue"
symbol = "▲ "

[buf]
symbol = "■ "
format = " [buf](italic) [$symbol $version $buf_version]($style)"

[c]
symbol = "ℂ "
format = " [$symbol($version(-$name))]($style)"

[conda]
symbol = "◯ "
format = " conda [$symbol$environment]($style)"

[dart]
symbol = "◁◅ "
format = " dart [$symbol($version )]($style)"

[docker_context]
symbol = "◧ "
format = " docker [$symbol$context]($style)"

[elixir]
symbol = "△ "
format = " exs [$symbol $version OTP $otp_version ]($style)"

[elm]
symbol = "◩ "
format = " elm [$symbol($version )]($style)"

[golang]
symbol = "∩ "
format = " go [$symbol($version )]($style)"

[haskell]
symbol = "❯λ "
format = " hs [$symbol($version )]($style)"

[java]
symbol = "∪ "
format = " java [${symbol}(${version} )]($style)"

[julia]
symbol = "◎ "
format = " jl [$symbol($version )]($style)"

[memory_usage]
symbol = "▪▫▪ "
format = " mem [${ram}( ${swap})]($style)"

[nim]
symbol = "▴▲▴ "
format = " nim [$symbol($version )]($style)"

[nix_shell]
style = 'bold italic dimmed blue'
symbol = '✶'
format = '[$symbol nix⎪$state⎪]($style) [$name](italic dimmed white)'
impure_msg = '[⌽](bold dimmed red)'
pure_msg = '[⌾](bold dimmed green)'
unknown_msg = '[◌](bold dimmed yellow)'

[spack]
symbol = "◇ "
format = " spack [$symbol$environment]($style)"
RSCODE_STARSHIP_EOF
    ok "starship.toml"

    write_file "$HOME/.config/rscode-setup/bashrc.sh" <<'RSCODE_BASHRC_EOF'
# ============================================================================
#  RSCode Setup - personalización de la terminal (cargado desde ~/.bashrc)
# ============================================================================
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

# Colores de Caelestia (si existen en esta máquina)
[ -f "$HOME/.local/state/caelestia/sequences.txt" ] && cat "$HOME/.local/state/caelestia/sequences.txt" 2>/dev/null

# Mejor ls
if command -v eza >/dev/null 2>&1; then
    alias ls='eza --icons --group-directories-first -1'
fi
alias l='ls' ll='ls -l' la='ls -a' lla='ls -la'

# Git
alias lg='lazygit' gd='git diff' ga='git add .' gc='git commit -am'
alias gl='git log' gs='git status' gst='git stash' gsp='git stash pop'
alias gp='git push' gpl='git pull' gsw='git switch' gsm='git switch main'
alias gb='git branch' gbd='git branch -d' gco='git checkout' gsh='git show'

# Saltar entre prompts en foot
mark_prompt_start() { printf '\e]133;A\e\\'; }

# Prompt, direnv y zoxide
if command -v starship >/dev/null 2>&1; then
    starship_precmd_user_func=mark_prompt_start
    eval "$(starship init bash)"
fi
command -v direnv >/dev/null 2>&1 && eval "$(direnv hook bash)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash --cmd cd)"

# Bienvenida
printf '\e[38;5;16m'
cat << 'ART'
     ______           __          __  _
    / ____/___ ____  / /__  _____/ /_(_)___ _
   / /   / __ `/ _ \/ / _ \/ ___/ __/ / __ `/
  / /___/ /_/ /  __/ /  __(__  ) /_/ / /_/ /
  \____/\__,_/\___/_/\___/____/\__/_/\__,_/
ART
printf '\e[0m'
command -v fastfetch >/dev/null 2>&1 && fastfetch --key-padding-left 5
RSCODE_BASHRC_EOF
    ok "~/.config/rscode-setup/bashrc.sh"

    touch "$HOME/.bashrc"
    if ! grep -q '# >>> rscode-setup >>>' "$HOME/.bashrc"; then
        {
            printf '\n# >>> rscode-setup >>>\n'
            printf '[ -f "$HOME/.config/rscode-setup/bashrc.sh" ] && . "$HOME/.config/rscode-setup/bashrc.sh"\n'
            printf '# <<< rscode-setup <<<\n'
        } >> "$HOME/.bashrc"
        ok "Bloque añadido a ~/.bashrc"
    else
        ok "~/.bashrc ya tenía el bloque de rscode-setup"
    fi
}

# ============================================================================
#  Ejecución
# ============================================================================
printf '\n%s%sRSCode Setup%s — instalación sin sudo en %s\n\n' "$BOLD" "$CYAN" "$RESET" "$HOME"

install_rscode

if ! install_fira_code; then
    warn "Fira Code no se pudo instalar; RSCode seguirá funcionando con otra fuente."
fi

install_config

if [ "$WITH_EXTENSIONS" -eq 1 ]; then
    install_extensions
else
    warn "Extensiones omitidas (--no-extensions)."
fi

if [ "$WITH_SHELL" -eq 1 ]; then
    configure_shell
else
    warn "Configuración de terminal omitida (--no-shell)."
fi

printf '\n%s%s¡Listo!%s\n\n' "$BOLD" "$GREEN" "$RESET"
printf '  Abre una terminal nueva (o ejecuta: %ssource ~/.bashrc%s) y lanza:\n' "$BOLD" "$RESET"
printf '      %srscode%s\n\n' "$BOLD" "$RESET"
printf '  RSCode está en: %s\n' "$APP_DIR"
printf '  Ajustes/tema:   %s\n' "$HOME/.rscode/User/settings.json"
printf '  Lanzador:       %s\n' "$DESKTOP_DIR/com.rokartur.rscode.desktop"
printf '  Nota: la primera vez que abras RSCode el tema Gruvbox ya estará puesto.\n\n'
