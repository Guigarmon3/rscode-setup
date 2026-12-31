# RSCode Setup

Instalador todo-en-uno de **RSCode** (Visual Studio Code reconstruido en Rust) con mi configuración personal: tema **Gruvbox Dark Soft**, fuente **Fira Code**, zoom con **Ctrl + rueda del ratón**, extensiones, atajos, terminal personalizada y **perfil volátil en RAM** (`rscode-ram`) como en mi PC.

- **Linux (Linux Mint / Ubuntu / Debian y derivadas):** `install.sh` — **sin `sudo`**, todo en tu carpeta de usuario y sin instalar paquetes del sistema.
- **Windows 10/11:** `install.bat` — **sin administrador**, todo en `%LOCALAPPDATA%` y `%USERPROFILE%`.

---

## Linux Mint (sin sudo)

Descarga el script y ejecútalo:

```bash
curl -fsSL -o install.sh https://raw.githubusercontent.com/Guigarmon3/rscode-setup/main/install.sh
bash install.sh
```

También puedes clonar el repo y ejecutarlo desde ahí:

```bash
git clone https://github.com/Guigarmon3/rscode-setup.git
cd rscode-setup
bash install.sh
```

No hace falta instalar nada antes: el script solo usa `bash`, `curl`/`wget`, `tar` y `python3`, que Linux Mint ya trae de serie. **No usa `sudo` ni `apt`**.

Al terminar, abre una terminal nueva (o ejecuta `source ~/.bashrc`) y lanza:

```bash
rscode
```

### Opciones

```bash
bash install.sh                 # instala todo (recomendado)
bash install.sh --no-shell      # no toca ~/.bashrc ni instala Starship/eza/zoxide/direnv/fastfetch
bash install.sh --no-extensions # no descarga extensiones
bash install.sh --no-ram        # sin la optimización de perfil en RAM (lanzadores normales)
bash install.sh --help
```

La optimización de RAM (`rscode-ram` / `rscode-gui`) tampoco necesita permisos: mueve `logs`, `workspaceStorage` y `globalStorage` a `/dev/shm/rscode-ram` y guarda una copia persistente en `~/.local/share/rscode-ram-store`, sincronizando al cerrar RSCode. Si tu sistema no tuviera `/dev/shm`, puedes usar `--no-ram`.

---

## Windows 10/11 (sin administrador)

1. Descarga [`install.bat`](https://raw.githubusercontent.com/Guigarmon3/rscode-setup/main/install.bat).
2. Haz doble clic en `install.bat`.

O desde PowerShell:

```powershell
Invoke-WebRequest -Uri https://raw.githubusercontent.com/Guigarmon3/rscode-setup/main/install.bat -OutFile install.bat
.\install.bat
```

El `.bat` se autoextrae un script de PowerShell (ya incluido en Windows), descarga RSCode desde las releases oficiales, lo instala en `%LOCALAPPDATA%\Programs\RSCode`, instala la fuente Fira Code por usuario, copia la configuración y descarga las extensiones.

- No pide administrador ni instala nada en `C:\Program Files`.
- Si SmartScreen avisa por ser un script descargado: **Más información → Ejecutar de todas formas**.
- Añade `rscode` al `PATH` de usuario y crea un acceso directo en el menú Inicio.
- En Windows se aplica toda la configuración de RSCode (tema, fuente, zoom, extensiones, atajos y terminal integrada). El prompt personalizado de Linux (Starship, eza, zoxide, direnv, fastfetch y alias de `.bashrc`) es específico de Bash/Linux y no se instala en Windows.

---

## Qué incluye

| Componente | Detalle |
|---|---|
| **RSCode** | Última versión oficial de [`rokartur/rscode`](https://github.com/rokartur/rscode) |
| **Tema** | `Gruvbox Dark Soft` (extensión `jdinhlife.gruvbox`) |
| **Fuente** | Fira Code (todos los pesos) + ligaduras activadas |
| **Zoom** | Ctrl + rueda del ratón en el **editor** y en la **terminal** |
| **Extensiones** | `jdinhlife.gruvbox`, `formulahendry.code-runner`, `ms-python.python`, `ms-python.debugpy`, `ms-python.vscode-python-envs`, `puzaricloud.sqlite-viewer-editor`, `seyyedkhandon.firacode` |
| **Atajos** | `Ctrl+Enter` para ejecutar el archivo actual con Code Runner |
| **Code Runner** | Se ejecuta en la terminal, guarda antes de ejecutar, Python con `python3 -u` |
| **Editor** | Minimap desactivado, zoom con Ctrl+rueda, colores de terminal personalizados |
| **Terminal integrada** | Fira Code, tamaño 14, ligaduras, cursor línea parpadeante, zoom con Ctrl+rueda, sin sugerencias |
| **Terminal de Linux** | Starship con mi tema, eza, zoxide (`cd` inteligente), direnv, fastfetch, alias de git y banner de bienvenida |
| **Optimización RAM (Linux)** | `rscode-ram`: logs y estado del perfil en `/dev/shm` (RAM) con copia persistente en disco y sincronización al cerrar la última ventana |

---

## Dónde queda todo

### Linux

| Ruta | Contenido |
|---|---|
| `~/.local/share/rscode/` | Aplicación RSCode |
| `~/.local/bin/rscode` | Comando `rscode` (wrapper que inicializa el perfil en RAM) |
| `~/.local/bin/rscode-gui` | Lanzador GUI con perfil en RAM y guardado al cerrar |
| `~/.local/bin/rscode-ram` | Script que gestiona el perfil volátil en RAM |
| `~/.local/share/rscode-ram-store/` | Copia persistente en disco del perfil volátil |
| `/dev/shm/rscode-ram/` | Perfil volátil en RAM (temporal, por usuario; se recrea al iniciar) |
| `~/.local/bin/{starship,eza,zoxide,direnv,fastfetch}` | Herramientas de terminal (solo si no las tenías ya) |
| `~/.local/share/fonts/FiraCode/` | Fuente Fira Code |
| `~/.local/share/applications/com.rokartur.rscode.desktop` | Acceso directo en el menú (usa `rscode-gui`) |
| `~/.rscode/User/settings.json` | Ajustes (tema, fuente, zoom, terminal…) |
| `~/.rscode/User/keybindings.json` | Atajos |
| `~/.config/starship.toml` | Tema de Starship |
| `~/.config/rscode-setup/bashrc.sh` | Personalización de terminal cargada desde `~/.bashrc` |

Los archivos que ya existieran se guardan como copia de seguridad con la extensión `.bak.AAAA-MM-DD-HHMMSS`.

### Windows

| Ruta | Contenido |
|---|---|
| `%LOCALAPPDATA%\Programs\RSCode\` | Aplicación RSCode |
| `%LOCALAPPDATA%\Programs\RSCode\bin\rscode.cmd` | Comando `rscode` (añadido al PATH de usuario) |
| `%LOCALAPPDATA%\Microsoft\Windows\Fonts\` | Fira Code (registrada por usuario en `HKCU`) |
| `%USERPROFILE%\.rscode\User\settings.json` | Ajustes |
| `%USERPROFILE%\.rscode\User\keybindings.json` | Atajos |
| `%USERPROFILE%\.rscode\extensions\` | Extensiones |

---

## Desinstalar

### Linux

```bash
rm -rf ~/.local/share/rscode ~/.local/share/rscode-ram-store
rm -f  ~/.local/bin/rscode ~/.local/bin/rscode-gui ~/.local/bin/rscode-ram
rm -rf /dev/shm/rscode-ram
rm -f  ~/.local/share/applications/com.rokartur.rscode.desktop
rm -rf ~/.local/share/fonts/FiraCode
rm -rf ~/.config/rscode-setup
```

Y borra el bloque `# >>> rscode-setup >>>` … `# <<< rscode-setup <<<` de tu `~/.bashrc`. Si quieres borrar también tus ajustes y extensiones de RSCode: `rm -rf ~/.rscode` (¡esto elimina toda tu configuración de RSCode!). Antes de borrar `~/.rscode`, ejecuta `rscode-ram save` con RSCode cerrado si quieres conservar el último estado guardado.

### Windows

1. Borra `%LOCALAPPDATA%\Programs\RSCode`.
2. Borra el acceso directo `RSCode` del menú Inicio.
3. Si quieres borrar ajustes y extensiones: borra `%USERPROFILE%\.rscode`.
4. Quita `%LOCALAPPDATA%\Programs\RSCode\bin` de tu PATH de usuario si lo añadiste.

---

## Créditos

- [RSCode](https://github.com/rokartur/rscode) por [rokartur](https://github.com/rokartur) (fork de Visual Studio Code / Code OSS).
- [Fira Code](https://github.com/tonsky/FiraCode) por Nikita Prokopov.
- Extensiones: sus respectivos autores.
