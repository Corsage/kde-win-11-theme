#!/usr/bin/env bash
set -euo pipefail

# Win12 Frosted Dark — Optional System Login Screen Installer (Plasma Login Manager & SDDM)
# Requires root/sudo because system display managers live under /etc and /var/lib (or /usr/share/sddm).
# Completely reversible via: sudo ./scripts/install-login.sh --uninstall

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="auto"
ACTION="install"
WALLPAPER_PATH=""
SYNC_WALLPAPER=true
THEME_VARIANT="auto"

usage() {
    cat <<EOF
Usage: sudo $0 [options]
  --target auto|plasmalogin|sddm   Display manager backend (default: auto-detect)
  --wallpaper <path>               Use a specific wallpaper image for the login screen
  --no-wallpaper                   Keep the existing login screen wallpaper
  --classic                        Use Win12-Adaptive instead of Win12-Adaptive-Glass (plasmalogin)
  --uninstall                      Revert login screen theme and config to stock defaults
  -h, --help                       Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --target)
            shift
            TARGET="${1:-}"
            [[ "$TARGET" =~ ^(auto|plasmalogin|sddm)$ ]] || { echo "Error: --target must be auto, plasmalogin, or sddm" >&2; exit 1; }
            ;;
        --target=*)
            TARGET="${1#*=}"
            [[ "$TARGET" =~ ^(auto|plasmalogin|sddm)$ ]] || { echo "Error: --target must be auto, plasmalogin, or sddm" >&2; exit 1; }
            ;;
        --wallpaper)
            shift
            WALLPAPER_PATH="${1:-}"
            [[ -n "$WALLPAPER_PATH" ]] || { echo "Error: --wallpaper requires a file path" >&2; exit 1; }
            ;;
        --wallpaper=*) WALLPAPER_PATH="${1#*=}" ;;
        --no-wallpaper) SYNC_WALLPAPER=false ;;
        --classic) THEME_VARIANT="Win12-Adaptive" ;;
        --uninstall) ACTION="uninstall" ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

if [[ "$(id -u)" -ne 0 ]]; then
    echo "Error: run this script with sudo (e.g. sudo $0)." >&2
    exit 1
fi

INVOKING_USER="${SUDO_USER:-}"
INVOKING_HOME=""
if [[ -n "$INVOKING_USER" ]]; then
    INVOKING_HOME="$(getent passwd "$INVOKING_USER" | cut -d: -f6 || true)"
fi

detect_target() {
    if [[ "$TARGET" != "auto" ]]; then
        return 0
    fi
    if systemctl is-enabled plasmalogin.service >/dev/null 2>&1 \
        || systemctl is-active plasmalogin.service >/dev/null 2>&1 \
        || command -v plasmalogin >/dev/null 2>&1; then
        TARGET="plasmalogin"
    elif systemctl is-enabled sddm.service >/dev/null 2>&1 \
        || systemctl is-active sddm.service >/dev/null 2>&1 \
        || command -v sddm >/dev/null 2>&1; then
        TARGET="sddm"
    else
        echo "Error: neither plasmalogin nor sddm was detected. Pass --target plasmalogin|sddm explicitly." >&2
        exit 1
    fi
}

resolve_wallpaper() {
    [[ "$SYNC_WALLPAPER" == true ]] || return 0
    if [[ -n "$WALLPAPER_PATH" ]]; then
        WALLPAPER_PATH="${WALLPAPER_PATH#file://}"
        if [[ ! -f "$WALLPAPER_PATH" ]]; then
            echo "Warning: wallpaper not found at '$WALLPAPER_PATH', skipping wallpaper sync." >&2
            WALLPAPER_PATH=""
        fi
        return 0
    fi

    # Try the invoking user's configured lock screen wallpaper first
    if [[ -n "$INVOKING_HOME" && -f "$INVOKING_HOME/.config/kscreenlockerrc" ]]; then
        local lock_img
        lock_img="$(grep -E '^Image=' "$INVOKING_HOME/.config/kscreenlockerrc" | head -n1 | cut -d= -f2- || true)"
        lock_img="${lock_img#file://}"
        if [[ -n "$lock_img" && -f "$lock_img" ]]; then
            WALLPAPER_PATH="$lock_img"
            return 0
        fi
    fi

    # Fallback to bundled theme wallpaper if present
    local bundled
    bundled="$(find "$ROOT_DIR/wallpapers/Win12-Midnight-Ribbon" -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) 2>/dev/null | head -n1 || true)"
    if [[ -n "$bundled" && -f "$bundled" ]]; then
        WALLPAPER_PATH="$bundled"
    fi
}

resolve_plasma_theme_variant() {
    if [[ "$THEME_VARIANT" != "auto" ]]; then
        return 0
    fi
    if [[ -n "$INVOKING_HOME" && -f "$INVOKING_HOME/.config/plasmarc" ]]; then
        local active
        active="$(grep -E '^name=' "$INVOKING_HOME/.config/plasmarc" | head -n1 | cut -d= -f2- | tr -d '[:space:]' || true)"
        if [[ "$active" == "Win12-Adaptive" || "$active" == "Win12-Adaptive-Glass" ]]; then
            THEME_VARIANT="$active"
            return 0
        fi
    fi
    THEME_VARIANT="Win12-Adaptive-Glass"
}

restore_selinux_context() {
    if command -v restorecon >/dev/null 2>&1; then
        restorecon -RF "$@" >/dev/null 2>&1 || true
    fi
}

install_plasmalogin() {
    local pl_home
    pl_home="$(getent passwd plasmalogin | cut -d: -f6 || true)"
    if [[ -z "$pl_home" || ! -d "$pl_home" ]]; then
        echo "Error: 'plasmalogin' system user or home directory not found." >&2
        exit 1
    fi

    resolve_plasma_theme_variant
    resolve_wallpaper

    echo "==> Syncing Win12 Frosted Dark ($THEME_VARIANT) to Plasma Login Manager ($pl_home)..."

    local data_dir="$pl_home/.local/share"
    local conf_dir="$pl_home/.config"
    local cache_dir="$pl_home/.cache"
    mkdir -p \
        "$data_dir/plasma/desktoptheme" \
        "$data_dir/color-schemes" \
        "$data_dir/icons" \
        "$data_dir/wallpapers" \
        "$conf_dir" \
        /etc/plasmalogin.conf.d

    # Copy neutral frosted desktop themes (with full Adaptive <-> Glass parity)
    rm -rf "$data_dir/plasma/desktoptheme/Win12-Adaptive" "$data_dir/plasma/desktoptheme/Win12-Adaptive-Glass"
    cp -a "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive" "$data_dir/plasma/desktoptheme/"
    cp -a "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive-Glass" "$data_dir/plasma/desktoptheme/"
    cp -a "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive/icons" "$data_dir/plasma/desktoptheme/Win12-Adaptive-Glass/"

    # Prefer the user's already-synced Win12Adaptive.colors if present, otherwise repo default
    if [[ -n "$INVOKING_HOME" && -f "$INVOKING_HOME/.local/share/color-schemes/Win12Adaptive.colors" ]]; then
        cp -a "$INVOKING_HOME/.local/share/color-schemes/Win12Adaptive.colors" "$data_dir/color-schemes/Win12Adaptive.colors"
    else
        cp -a "$ROOT_DIR/color-schemes/"*.colors "$data_dir/color-schemes/"
    fi

    rm -rf "$data_dir/icons/Win12-Fluent-Dark"
    cp -a "$ROOT_DIR/icons/Win12-Fluent-Dark" "$data_dir/icons/"

    # Write plasmalogin user theme & color config
    printf '[Theme]\nname=%s\n' "$THEME_VARIANT" > "$conf_dir/plasmarc"

    # Build kdeglobals from Win12Adaptive.colors + icon theme
    cat > "$conf_dir/kdeglobals" <<EOF
[General]
ColorScheme=Win12Adaptive

[Icons]
Theme=Win12-Fluent-Dark
EOF
    if [[ -f "$data_dir/color-schemes/Win12Adaptive.colors" ]]; then
        # Append [Colors:*] sections so Qt/Kirigami greeter picks up every color role immediately
        awk '/^\[Colors:/{flag=1} /^\[(General|KDE|WM)\]/{flag=0} flag{print}' \
            "$data_dir/color-schemes/Win12Adaptive.colors" >> "$conf_dir/kdeglobals"
    fi

    # Sync cursor theme if configured for invoking user
    if [[ -n "$INVOKING_HOME" && -f "$INVOKING_HOME/.config/kcminputrc" ]]; then
        cp -a "$INVOKING_HOME/.config/kcminputrc" "$conf_dir/kcminputrc"
    fi

    # Copy wallpaper into plasmalogin's own data directory (readable by plasmalogin user)
    rm -f "$data_dir/wallpapers/win12-login."*
    if [[ "$SYNC_WALLPAPER" == true && -n "$WALLPAPER_PATH" && -f "$WALLPAPER_PATH" ]]; then
        local ext="${WALLPAPER_PATH##*.}"
        [[ "$ext" =~ ^[A-Za-z0-9]{2,5}$ ]] || ext="png"
        local dst_wp="$data_dir/wallpapers/win12-login.$ext"
        cp -f "$WALLPAPER_PATH" "$dst_wp"
        chmod 644 "$dst_wp"
        cat > /etc/plasmalogin.conf.d/90-win12-theme.conf <<EOF
# Managed by Win12 Frosted Dark (scripts/install-login.sh)
[Greeter]
WallpaperPlugin=org.kde.image

[Greeter][Wallpaper][org.kde.image][General]
Image=file://$dst_wp
PreviewImage=file://$dst_wp
EOF
        chmod 644 /etc/plasmalogin.conf.d/90-win12-theme.conf
        echo "    Wallpaper synced: $dst_wp"
    else
        rm -f /etc/plasmalogin.conf.d/90-win12-theme.conf
    fi

    # Clear stale plasma SVG/theme caches for plasmalogin user
    rm -f "$cache_dir/plasma_theme_"* "$cache_dir/plasma-svgelements-"* "$cache_dir/icon-cache.kcache" 2>/dev/null || true

    chown -R plasmalogin:plasmalogin "$pl_home/.local" "$conf_dir"
    [[ -d "$cache_dir" ]] && chown -R plasmalogin:plasmalogin "$cache_dir"
    restore_selinux_context "$pl_home" /etc/plasmalogin.conf.d

    echo "==> Plasma Login Manager updated. Changes take effect on next logout or reboot."
}

uninstall_plasmalogin() {
    local pl_home
    pl_home="$(getent passwd plasmalogin | cut -d: -f6 || true)"
    echo "==> Reverting Plasma Login Manager to stock defaults..."
    rm -f /etc/plasmalogin.conf.d/90-win12-theme.conf
    if [[ -n "$pl_home" && -d "$pl_home" ]]; then
        rm -rf \
            "$pl_home/.local/share/plasma/desktoptheme/Win12-Adaptive" \
            "$pl_home/.local/share/plasma/desktoptheme/Win12-Adaptive-Glass" \
            "$pl_home/.local/share/color-schemes/Win12Adaptive.colors" \
            "$pl_home/.local/share/icons/Win12-Fluent-Dark" \
            "$pl_home/.local/share/wallpapers/win12-login."* \
            "$pl_home/.config/plasmarc" \
            "$pl_home/.config/kdeglobals" \
            "$pl_home/.cache/plasma_theme_"* \
            "$pl_home/.cache/plasma-svgelements-"* 2>/dev/null || true
    fi
    echo "==> Plasma Login Manager reverted."
}

install_sddm() {
    resolve_wallpaper

    local themes_root="/usr/share/sddm/themes"
    local custom_theme_dir=false
    if ! mkdir -p "$themes_root" 2>/dev/null || [[ ! -w "$themes_root" ]]; then
        # Immutable /usr fallback (e.g. ostree/atomic distros running SDDM)
        themes_root="/var/lib/sddm/themes"
        mkdir -p "$themes_root"
        custom_theme_dir=true
    fi

    local dst="$themes_root/win12-dark"
    echo "==> Installing Win12 Frosted Dark SDDM theme to $dst..."
    rm -rf "$dst"
    cp -a "$ROOT_DIR/sddm/themes/win12-dark" "$dst"

    if [[ "$SYNC_WALLPAPER" == true && -n "$WALLPAPER_PATH" && -f "$WALLPAPER_PATH" ]]; then
        local ext="${WALLPAPER_PATH##*.}"
        [[ "$ext" =~ ^[A-Za-z0-9]{2,5}$ ]] || ext="png"
        cp -f "$WALLPAPER_PATH" "$dst/background.$ext"
        chmod 644 "$dst/background.$ext"
        printf '[General]\nbackground=background.%s\n' "$ext" > "$dst/theme.conf.user"
    fi

    mkdir -p /etc/sddm.conf.d
    {
        echo "# Managed by Win12 Frosted Dark (scripts/install-login.sh)"
        echo "[Theme]"
        echo "Current=win12-dark"
        if [[ "$custom_theme_dir" == true ]]; then
            echo "ThemeDir=$themes_root"
        fi
    } > /etc/sddm.conf.d/90-win12-theme.conf
    chmod 644 /etc/sddm.conf.d/90-win12-theme.conf

    restore_selinux_context "$dst" /etc/sddm.conf.d
    echo "==> SDDM theme installed. Preview anytime with: sddm-greeter-qt6 --test-mode --theme $dst"
}

uninstall_sddm() {
    echo "==> Reverting SDDM theme to stock defaults..."
    rm -f /etc/sddm.conf.d/90-win12-theme.conf
    rm -rf /usr/share/sddm/themes/win12-dark /var/lib/sddm/themes/win12-dark 2>/dev/null || true
    echo "==> SDDM theme removed."
}

detect_target
if [[ "$ACTION" == "uninstall" ]]; then
    case "$TARGET" in
        plasmalogin) uninstall_plasmalogin ;;
        sddm) uninstall_sddm ;;
    esac
else
    case "$TARGET" in
        plasmalogin) install_plasmalogin ;;
        sddm) install_sddm ;;
    esac
fi
