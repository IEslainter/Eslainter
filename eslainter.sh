#!/usr/bin/env bash

# ==========================================
# ESLAINTER LINUX INSTALLER
# Version 1.2
# Ubuntu Gaming Edition
# Repository: IEslainter/Eslainter
# ==========================================

set -u

BLUE='\033[0;34m'
GREEN='\033[0;32m'
RED='\033[0;31m'
RESET='\033[0m'

FAILED=()

log()  { echo -e "${BLUE}[ESLAINTER]${RESET} $1"; }
ok()   { echo -e "${GREEN}[OK]${RESET} $1"; }
fail() { echo -e "${RED}[ERROR]${RESET} $1"; }
die()  { fail "$1"; exit 1; }

[[ $EUID -ne 0 ]] || die "Ejecuta este script sin sudo."
[[ -f /etc/os-release ]] || die "Sistema operativo no identificado."
source /etc/os-release
[[ "${ID:-}" == "ubuntu" ]] || die "Este instalador está diseñado para Ubuntu."

sudo -v || exit 1

echo "=========================================="
echo "       ESLAINTER LINUX INSTALLER"
echo "=========================================="

# ==========================================
# DEPENDENCIAS
# ==========================================

log "Preparando sistema..."

sudo apt-get update || die "Falló apt-get update."

# universe debe estar activo antes de instalar flatpak
sudo apt-get install -y software-properties-common ||
    die "No se pudo instalar software-properties-common."
sudo add-apt-repository -y universe || die "No se pudo activar universe."
sudo add-apt-repository -y multiverse || fail "No se pudo activar multiverse."
sudo apt-get update || die "Falló apt-get update."

sudo apt-get install -y \
    flatpak \
    curl \
    wget \
    git \
    ca-certificates \
    xdg-user-dirs || die "Faltan dependencias."

# ==========================================
# FLATHUB
# ==========================================

log "Configurando Flathub..."

sudo flatpak remote-add --system --if-not-exists \
    flathub https://flathub.org/repo/flathub.flatpakrepo ||
    die "No se pudo configurar Flathub."

# ==========================================
# INSTALADORES
# ==========================================

install_apt() {
    local package="$1"

    log "Instalando $package..."

    if dpkg-query -W -f='${Status}' "$package" 2>/dev/null |
       grep -q 'ok installed'; then
        ok "$package ya está instalado."
    elif sudo apt-get install -y "$package"; then
        ok "$package instalado."
    else
        fail "No se pudo instalar $package."
        FAILED+=("$package")
    fi
}

install_flatpak() {
    local app="$1"

    log "Instalando $app..."

    if flatpak info "$app" >/dev/null 2>&1; then
        ok "$app ya está instalado."
    elif sudo flatpak install --system -y flathub "$app"; then
        ok "$app instalado."
    else
        fail "No se pudo instalar $app."
        FAILED+=("$app")
    fi
}

# ==========================================
# HERRAMIENTAS GAMING
# ==========================================

for package in gamemode mangohud antimicrox; do
    install_apt "$package"
done

# gamescope no está en los repositorios de todas las versiones de Ubuntu
if LC_ALL=C apt-cache policy gamescope | grep -q 'Candidate: [0-9]'; then
    install_apt gamescope
else
    log "gamescope no está disponible por APT; se omite."
fi

# ==========================================
# APLICACIONES FLATPAK
# ==========================================

FLATPAK_APPS=(
    com.valvesoftware.Steam
    com.heroicgameslauncher.hgl
    net.lutris.Lutris
    com.usebottles.bottles
    net.davidotek.pupgui2
    io.github.benjamimgois.goverlay
    org.freedesktop.Platform.VulkanLayer.MangoHud//25.08
    org.freedesktop.Platform.VulkanLayer.gamescope//25.08
    org.libretro.RetroArch
    org.DolphinEmu.dolphin-emu
    com.discordapp.Discord
    org.mozilla.firefox
    org.videolan.VLC
    org.gimp.GIMP
    com.obsproject.Studio
)

for app in "${FLATPAK_APPS[@]}"; do
    install_flatpak "$app"
done

# ==========================================
# GOOGLE CHROME
# ==========================================

if [[ "$(dpkg --print-architecture)" != "amd64" ]]; then
    FAILED+=("Google Chrome: arquitectura no compatible")
elif command -v google-chrome-stable >/dev/null 2>&1; then
    ok "Chrome ya está instalado."
else
    log "Instalando Google Chrome..."
    TMP_DIR="$(mktemp -d)"
    chmod 755 "$TMP_DIR"
    TMP_DEB="$TMP_DIR/chrome.deb"

    if wget -q https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb \
            -O "$TMP_DEB" &&
       sudo apt-get install -y "$TMP_DEB"; then
        ok "Chrome instalado."
    else
        fail "No se pudo instalar Chrome."
        FAILED+=("Google Chrome")
    fi

    rm -rf "$TMP_DIR"
fi

# ==========================================
# ACCESOS DIRECTOS
# ==========================================

log "Creando accesos directos..."

xdg-user-dirs-update 2>/dev/null || true
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
mkdir -p "$DESKTOP_DIR"

create_shortcut() {
    local app="$1" directory target="$DESKTOP_DIR/$1.desktop"

    for directory in \
        "$HOME/.local/share/flatpak/exports/share/applications" \
        /var/lib/flatpak/exports/share/applications \
        "$HOME/.local/share/applications" \
        /usr/share/applications
    do
        if [[ -f "$directory/$app.desktop" ]] &&
           cp -f "$directory/$app.desktop" "$target"; then
            chmod +x "$target"
            gio set "$target" metadata::trusted true 2>/dev/null || true
            ok "Acceso directo creado: $app"
            return
        fi
    done

    fail "No se pudo crear el acceso directo: $app"
    FAILED+=("Acceso directo $app")
}

for app in "${FLATPAK_APPS[@]}"; do
    case "$app" in
        org.freedesktop.Platform.*) ;;  # extensiones, no tienen icono
        *) create_shortcut "$app" ;;
    esac
done

# ==========================================
# FONDO DE PANTALLA
# ==========================================

log "Configurando fondo..."

WALLPAPER_DIR="$HOME/Pictures/Eslainter"
WALLPAPER="$WALLPAPER_DIR/eslainter-wallpaper.png"
WALLPAPER_URL="https://raw.githubusercontent.com/IEslainter/Eslainter/main/eslainter-wallpaper.png"

mkdir -p "$WALLPAPER_DIR"

set_wallpaper() {
    local desktop="${XDG_CURRENT_DESKTOP:-}"

    if [[ "$desktop" == *GNOME* ]]; then
        gsettings set org.gnome.desktop.background \
            picture-uri "file://$WALLPAPER" || return 1
        gsettings set org.gnome.desktop.background \
            picture-uri-dark "file://$WALLPAPER" 2>/dev/null || true

    # XFCE, o una sesión Openbox con xfce4-panel y sin XDG_CURRENT_DESKTOP
    elif [[ "$desktop" == *XFCE* ]] || pgrep -x xfce4-panel >/dev/null; then
        [[ -n "${DISPLAY:-}" ]] || return 1
        install_apt xfdesktop4
        install_apt x11-xserver-utils

        # Para que xfdesktop encuentre los iconos de Flatpak
        export XDG_DATA_DIRS="/var/lib/flatpak/exports/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"

        xfdesktop --quit >/dev/null 2>&1
        sleep 2
        nohup xfdesktop >/dev/null 2>&1 &
        sleep 3

        local monitor property changed=1
        while IFS= read -r monitor; do
            property="/backdrop/screen0/monitor$monitor/workspace0/last-image"
            xfconf-query -c xfce4-desktop -p "$property" \
                -n -t string -s "$WALLPAPER" && changed=0
        done < <(xrandr | awk '/ connected/{print $1}')

        xfdesktop --reload
        return "$changed"
    else
        return 1
    fi
}

TMP_WALLPAPER="$(mktemp)"

# Descarga a un temporal para no dañar un fondo anterior si falla
if curl -fL "$WALLPAPER_URL" -o "$TMP_WALLPAPER" &&
   install -m 644 "$TMP_WALLPAPER" "$WALLPAPER"; then
    if set_wallpaper; then
        ok "Fondo configurado."
    else
        fail "No se pudo aplicar el fondo automáticamente."
        FAILED+=("Aplicar fondo: $WALLPAPER")
    fi
else
    fail "No se pudo descargar el fondo."
    FAILED+=("Descargar fondo")
fi

rm -f "$TMP_WALLPAPER"

# ==========================================
# RESUMEN
# ==========================================

echo
echo "=========================================="
echo "       ESLAINTER INSTALLER"
echo "=========================================="

if [[ ${#FAILED[@]} -eq 0 ]]; then
    ok "Instalación completada."
else
    fail "Elementos que necesitan revisión:"
    printf ' - %s\n' "${FAILED[@]}"
fi

echo
echo "Eslainter Linux Installer finalizado."
echo "=========================================="
