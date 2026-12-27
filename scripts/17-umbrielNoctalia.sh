#!/bin/bash
# MENU_DESC: Install & configure Umbriel and Noctalia
# CATEGORY: NOCTALIA
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro
load_env

if ! is_dnf && ! is_debian; then
    echo -e "${C_YELLOW}Umbriel and Noctalia are supported on Fedora (Terra) and Debian 13+/sid (pkg.noctalia.dev). Skipping.${C_RESET}"
    exit 0
fi

if is_debian && [ "$(dpkg --print-architecture)" != "amd64" ]; then
    echo -e "${C_YELLOW}Noctalia Debian APT repository currently targets amd64 only. Skipping.${C_RESET}"
    exit 0
fi

STYLE_DIR="$DOTFILES_DIR/style/noctalia"
BACKUP_SUFFIX="bak-$(date +%Y%m%d-%H%M%S)"
TEMP_DIR="$(mktemp -d)"
cleanup() { rm -rf "$TEMP_DIR"; }
trap cleanup EXIT

# ─── Helpers ──────────────────────────────────────────────────────────────────

# Copies a tracked config file (or renders @HOME@ placeholders) with idempotency,
# timestamped backup on changes, and full respect for --only-missing.
install_config_file() {
    local src=$1 dst=$2 label=$3 expand_home=${4:-0} rendered
    if only_missing && [ -e "$dst" ]; then
        keep_existing "$label ($dst)"
        return 0
    fi

    rendered="$TEMP_DIR/rendered-$(basename "$dst")"
    if [ "$expand_home" -eq 1 ]; then
        sed "s|@HOME@|$HOME|g" "$src" > "$rendered"
    else
        cp "$src" "$rendered"
    fi

    mkdir -p "$(dirname "$dst")"
    if [ -f "$dst" ] && cmp -s "$rendered" "$dst"; then
        echo -e "${C_YELLOW}$label is already up to date.${C_RESET}"
        return 0
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        cp -a "$dst" "${dst}.${BACKUP_SUFFIX}"
        echo -e "${C_YELLOW}Backup created: ${dst}.${BACKUP_SUFFIX}${C_RESET}"
    fi
    cp "$rendered" "$dst"
    echo -e "${C_GREEN}Applied $label -> $dst${C_RESET}"
}

write_generated_file() {
    local dst=$1 label=$2 content=$3 rendered
    if only_missing && [ -e "$dst" ]; then
        keep_existing "$label ($dst)"
        return 0
    fi

    rendered="$TEMP_DIR/generated-$(basename "$dst")"
    printf '%s\n' "$content" > "$rendered"
    mkdir -p "$(dirname "$dst")"
    if [ -f "$dst" ] && cmp -s "$rendered" "$dst"; then
        echo -e "${C_YELLOW}$label is already up to date.${C_RESET}"
        return 0
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        cp -a "$dst" "${dst}.${BACKUP_SUFFIX}"
        echo -e "${C_YELLOW}Backup created: ${dst}.${BACKUP_SUFFIX}${C_RESET}"
    fi
    cp "$rendered" "$dst"
    echo -e "${C_GREEN}Applied $label -> $dst${C_RESET}"
}

# ─── 1. Repository & Packages (Fedora Terra / Debian pkg.noctalia.dev) ────────
if is_dnf; then
    print_header "Installing Terra Repository & Umbriel / Noctalia Packages (Fedora)"

    if rpm -q terra-release &> /dev/null; then
        echo -e "${C_YELLOW}Terra repository is already installed.${C_RESET}"
    else
        echo "Adding Terra repository (Fyra Labs)..."
        sudo dnf install -y --nogpgcheck \
            --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
            terra-release
    fi

    PACKAGES=(
        noctalia
        umbriel-nightly
        umbriel-nightly-bash-completion
        umbriel-nightly-zsh-completion
        xdg-desktop-portal-umbriel-nightly
        xdg-desktop-portal-gtk
        xdg-utils
        luciole-nightly
        luciole-nightly-bash-completion
        luciole-nightly-zsh-completion
        nwg-look
        qt6ct
        sassc
        git
        ptyxis
        nautilus
        gnome-calculator
        grim
        slurp
        wl-clipboard
        brightnessctl
        pavucontrol
        adwaita-sans-fonts
        adwaita-mono-fonts
    )

    install_packages "17 - Umbriel, Noctalia e dependencias" "${PACKAGES[@]}"

elif is_debian; then
    print_header "Installing Noctalia APT Repository & Packages (Debian)"

    ensure_command wget wget wget

    if installed_package nickh-archive-keyring > /dev/null 2>&1; then
        echo -e "${C_YELLOW}nickh-archive-keyring is already installed.${C_RESET}"
    else
        echo "Installing Noctalia APT signing keyring..."
        wget -qO "$TEMP_DIR/nickh-archive-keyring.deb" "https://pkg.noctalia.dev/deb/nickh-archive-keyring.deb"
        sudo dpkg -i "$TEMP_DIR/nickh-archive-keyring.deb"
    fi

    noctalia_suite="trixie"
    if [ "${VERSION_CODENAME:-}" = "sid" ] || { [ -z "${VERSION_ID:-}" ] && grep -qi 'sid' /etc/debian_version 2> /dev/null; }; then
        noctalia_suite="sid"
    fi
    NOCTALIA_SRC="/etc/apt/sources.list.d/noctalia-${noctalia_suite}.sources"

    if only_missing && [ -f "$NOCTALIA_SRC" ]; then
        keep_existing "$NOCTALIA_SRC"
    elif [ -f "$NOCTALIA_SRC" ]; then
        echo -e "${C_YELLOW}$NOCTALIA_SRC already configured.${C_RESET}"
    else
        echo "Adding Noctalia APT source ($noctalia_suite)..."
        wget -qO "$TEMP_DIR/noctalia.sources" "https://pkg.noctalia.dev/deb/noctalia-${noctalia_suite}.sources"
        sudo install -m 0644 "$TEMP_DIR/noctalia.sources" "$NOCTALIA_SRC"
    fi

    sudo apt-get update

    NOCTALIA_CORE=(
        noctalia
        umbriel
        xdg-desktop-portal-umbriel
        luciole
    )
    COMPANION_PKGS=(
        xdg-desktop-portal-gtk
        xdg-utils
        nwg-look
        qt6ct
        sassc
        git
        ptyxis
        nautilus
        gnome-calculator
        grim
        slurp
        wl-clipboard
        brightnessctl
        pavucontrol
        gvfs
        sound-theme-freedesktop
        fonts-cantarell
        fonts-inter
        fonts-noto-color-emoji
    )

    # On Debian 13 (trixie), umbriel and its wlroots/libdrm/libinput/libxkbcommon deps live
    # in pkg.noctalia.dev's trixie-backports suite (pin priority 100), so missing core
    # packages need -t trixie-backports to pull their matching backported libraries.
    if [ "$noctalia_suite" = "trixie" ]; then
        missing_core=()
        for pkg in "${NOCTALIA_CORE[@]}"; do
            if ! installed_package "$pkg" > /dev/null 2>&1; then
                missing_core+=("$pkg")
            fi
        done
        if [ ${#missing_core[@]} -gt 0 ]; then
            apt_opts=()
            if [ "${NO_WEAK_DEPS:-0}" = "1" ]; then
                apt_opts+=(--no-install-recommends)
            fi
            sudo apt-get install -y -t trixie-backports "${apt_opts[@]}" "${missing_core[@]}"
        else
            echo -e "${C_YELLOW}All Noctalia core packages are already installed.${C_RESET}"
        fi
        install_missing_packages "${COMPANION_PKGS[@]}"
        offer_package_upgrades "17 - Umbriel, Noctalia e dependencias" "${NOCTALIA_CORE[@]}" "${COMPANION_PKGS[@]}"
    else
        install_packages "17 - Umbriel, Noctalia e dependencias" "${NOCTALIA_CORE[@]}" "${COMPANION_PKGS[@]}"
    fi
fi

# ─── 2. Themes, Icons & Cursor (Orchis-Dark, Tela-circle-dark, Vimix) ─────────
print_header "Installing Orchis Theme, Tela Circle Icons & Vimix Cursors"

theme_installed() {
    local name=$1 dir
    shift
    for dir in "$@"; do
        [ -e "$dir/$name" ] && return 0
    done
    return 1
}

install_from_repo() {
    local name=$1 repo=$2
    shift 2
    echo "Downloading $name..."
    rm -rf "${TEMP_DIR:?}/$name"
    git clone --depth=1 "$repo" "$TEMP_DIR/$name"
    (
        cd "$TEMP_DIR/$name"
        ./install.sh "$@"
    )
    record_version "$name" "$(git -C "$TEMP_DIR/$name" rev-parse --short=12 HEAD)"
}

# Latest commit of a repository (12 characters, as recorded), or nothing if unreachable.
# The empty result is handled by the callers ("could not check"), hence the || true.
remote_head() {
    git ls-remote "$1" HEAD 2> /dev/null | cut -c1-12 || true
}

THEME_DIRS=("$HOME/.themes" "$HOME/.local/share/themes" "${XDG_DATA_HOME:-$HOME/.local/share}/themes")
ICON_DIRS=("$HOME/.local/share/icons" "$HOME/.icons")
mkdir -p "$HOME/.themes" "$HOME/.local/share/icons"

THEMES=(
    "Orchis-theme|https://github.com/vinceliuice/Orchis-theme.git|Orchis-Dark|theme"
    "Tela-circle-icon-theme|https://github.com/vinceliuice/Tela-circle-icon-theme.git|Tela-circle-dark|icon"
    "Vimix-cursors|https://github.com/vinceliuice/Vimix-cursors.git|Vimix-cursors|icon"
)

theme_lines=()
theme_updates=()
for entry in "${THEMES[@]}"; do
    IFS='|' read -r name repo folder kind <<< "$entry"
    if [ "$kind" = "theme" ]; then
        dirs=("${THEME_DIRS[@]}")
    else
        dirs=("${ICON_DIRS[@]}")
    fi
    if ! theme_installed "$folder" "${dirs[@]}"; then
        install_from_repo "$name" "$repo"
        continue
    fi
    latest="$(remote_head "$repo")"
    current="$(recorded_version "$name")"
    if [ -z "$latest" ]; then
        echo -e "${C_YELLOW}$name is installed; could not check for a newer version.${C_RESET}"
    elif [ "$current" != "$latest" ]; then
        theme_lines+=("$name $current -> $latest")
        theme_updates+=("$entry")
    else
        echo -e "${C_YELLOW}$name is installed and up to date.${C_RESET}"
    fi
done

if confirm_updates "Temas Noctalia (GTK, icones e cursores)" "${theme_lines[@]}"; then
    for entry in "${theme_updates[@]}"; do
        IFS='|' read -r name repo _ _ <<< "$entry"
        install_from_repo "$name" "$repo"
    done
fi

# ─── 3. Umbriel Configuration & Keybinds ──────────────────────────────────────
print_header "Configuring Umbriel"

install_config_file \
    "$STYLE_DIR/umbriel/config.toml" \
    "$HOME/.config/umbriel/config.toml" \
    "Umbriel config.toml"

install_config_file \
    "$STYLE_DIR/umbriel/keybinds.toml" \
    "$HOME/.config/umbriel/keybinds.toml" \
    "Umbriel keybinds.toml"

# ─── 4. Noctalia Configuration & OrchisDark Palette ───────────────────────────
print_header "Configuring Noctalia"

mkdir -p "$HOME/.config/noctalia/colorschemes" \
         "$HOME/.config/noctalia/palettes" \
         "$HOME/.local/state/noctalia"

install_config_file \
    "$STYLE_DIR/noctalia/palettes/OrchisDark.json" \
    "$HOME/.config/noctalia/palettes/OrchisDark.json" \
    "Noctalia OrchisDark palette"

install_config_file \
    "$STYLE_DIR/noctalia/settings.toml" \
    "$HOME/.local/state/noctalia/settings.toml" \
    "Noctalia settings.toml" \
    1

if [ ! -e "$HOME/.local/state/noctalia/.setup-complete" ]; then
    touch "$HOME/.local/state/noctalia/.setup-complete"
fi

WALLPAPER_DIR="$HOME/Imagens/wallpapers"
WALLPAPER_PATH="$WALLPAPER_DIR/wallpaper.jpg"
mkdir -p "$WALLPAPER_DIR"
if [ -n "${WALLPAPER_IMAGE:-}" ] && [ -f "$WALLPAPER_IMAGE" ] && [ ! -e "$WALLPAPER_PATH" ]; then
    cp "$WALLPAPER_IMAGE" "$WALLPAPER_PATH"
    echo -e "${C_GREEN}Copied WALLPAPER_IMAGE from .env to $WALLPAPER_PATH${C_RESET}"
fi

# ─── 5. Luciole Configuration ─────────────────────────────────────────────────
print_header "Configuring Luciole"

install_config_file \
    "$STYLE_DIR/luciole/config.toml" \
    "$HOME/.config/luciole/config.toml" \
    "Luciole config.toml"

install_config_file \
    "$STYLE_DIR/luciole/settings.toml" \
    "$HOME/.config/luciole/settings.toml" \
    "Luciole settings.toml"

install_config_file \
    "$STYLE_DIR/luciole/colors.toml" \
    "$HOME/.config/luciole/colors.toml" \
    "Luciole colors.toml"

# ─── 6. GTK3, GTK4, Qt6, Icons & Cursor ───────────────────────────────────────
print_header "Applying GTK, Qt6, Icon & Cursor Settings"

# GTK-4.0 / libadwaita symlinks (matching the Orchis-Dark setup)
mkdir -p "$HOME/.config/gtk-4.0"
if [ -d "$HOME/.themes/Orchis-Dark/gtk-4.0" ]; then
    for item in assets gtk.css gtk-dark.css; do
        target="$HOME/.themes/Orchis-Dark/gtk-4.0/$item"
        link="$HOME/.config/gtk-4.0/$item"
        [ -e "$target" ] || continue
        if only_missing && { [ -e "$link" ] || [ -L "$link" ]; }; then
            keep_existing "GTK 4 $item ($link)"
            continue
        fi
        if [ -L "$link" ] && [ "$(readlink "$link")" = "$target" ]; then
            continue
        fi
        if [ -e "$link" ] && [ ! -L "$link" ]; then
            cp -a "$link" "${link}.${BACKUP_SUFFIX}"
            rm -rf "$link"
        else
            rm -f "$link"
        fi
        ln -s "$target" "$link"
    done
    echo -e "${C_GREEN}GTK 4 Orchis-Dark symlinks configured.${C_RESET}"
fi

if is_dnf; then
    UI_FONT="Adwaita Sans 11"
    DOC_FONT="Adwaita Sans 12"
    MONO_FONT="Adwaita Mono 11"
else
    UI_FONT="Cantarell 11"
    DOC_FONT="Cantarell 12"
    MONO_FONT="Monospace 11"
fi

GTK_SETTINGS_CONTENT="[Settings]
gtk-theme-name=Orchis-Dark
gtk-icon-theme-name=Tela-circle-dark
gtk-cursor-theme-name=Vimix-cursors
gtk-cursor-theme-size=24
gtk-font-name=${UI_FONT}
gtk-application-prefer-dark-theme=1
gtk-enable-primary-paste=0"

write_generated_file "$HOME/.config/gtk-3.0/settings.ini" "GTK 3 settings.ini" "$GTK_SETTINGS_CONTENT"
write_generated_file "$HOME/.config/gtk-4.0/settings.ini" "GTK 4 settings.ini" "$GTK_SETTINGS_CONTENT"

CURSOR_DEFAULT_CONTENT="[Icon Theme]
Name=Default
Comment=Default Cursor Theme
Inherits=Vimix-cursors"

write_generated_file "$HOME/.local/share/icons/default/index.theme" "Default cursor fallback" "$CURSOR_DEFAULT_CONTENT"

install_config_file \
    "$STYLE_DIR/qt6ct/qt6ct.conf" \
    "$HOME/.config/qt6ct/qt6ct.conf" \
    "Qt6ct configuration"

ENV_THEME_CONTENT="QT_QPA_PLATFORMTHEME=qt6ct
XCURSOR_THEME=Vimix-cursors
XCURSOR_SIZE=24"

write_generated_file "$HOME/.config/environment.d/60-umbriel-theme.conf" "Session theme environment" "$ENV_THEME_CONTENT"

# org.gnome.desktop.interface is read by xdg-desktop-portal-gtk and GTK apps on Umbriel as well
apply_gsettings_key() {
    local key=$1 value=$2
    if only_missing && command -v dconf &> /dev/null; then
        local current
        current="$(dconf read "/org/gnome/desktop/interface/$key" 2> /dev/null)" || current=""
        if [ -n "$current" ]; then
            return 0
        fi
    fi
    gsettings set org.gnome.desktop.interface "$key" "$value"
}

apply_interface_gsettings() {
    apply_gsettings_key gtk-theme 'Orchis-Dark'
    apply_gsettings_key icon-theme 'Tela-circle-dark'
    apply_gsettings_key cursor-theme 'Vimix-cursors'
    apply_gsettings_key cursor-size 24
    apply_gsettings_key color-scheme 'prefer-dark'
    apply_gsettings_key accent-color 'blue'
    apply_gsettings_key font-name "$UI_FONT"
    apply_gsettings_key document-font-name "$DOC_FONT"
    apply_gsettings_key monospace-font-name "$MONO_FONT"
    apply_gsettings_key clock-format '24h'
    apply_gsettings_key clock-show-date true
    apply_gsettings_key clock-show-seconds true
    apply_gsettings_key clock-show-weekday true
    apply_gsettings_key show-battery-percentage true
    apply_gsettings_key gtk-enable-primary-paste false
}

if command -v gsettings &> /dev/null && { is_gnome || command -v umbriel &> /dev/null; }; then
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        if apply_interface_gsettings; then
            echo -e "${C_GREEN}Interface gsettings applied.${C_RESET}"
        else
            echo -e "${C_YELLOW}Could not apply interface gsettings in the current session.${C_RESET}"
        fi
    elif command -v dbus-run-session &> /dev/null; then
        # Isolated bus for TTY/headless runs; failure is handled with a warning
        if dbus-run-session -- bash -c "set -e; CONFIG_MODE='${CONFIG_MODE}'; UI_FONT='${UI_FONT}'; DOC_FONT='${DOC_FONT}'; MONO_FONT='${MONO_FONT}'; $(declare -f only_missing apply_gsettings_key apply_interface_gsettings); apply_interface_gsettings" > /dev/null 2>&1; then
            echo -e "${C_GREEN}Interface gsettings applied (via dbus-run-session).${C_RESET}"
        else
            echo -e "${C_YELLOW}No active D-Bus session; interface gsettings can be applied after graphical login.${C_RESET}"
        fi
    else
        echo -e "${C_YELLOW}No active D-Bus session; skipping interface gsettings.${C_RESET}"
    fi
fi

if command -v gtk-update-icon-cache &> /dev/null && [ -d "$HOME/.local/share/icons/Tela-circle-dark" ]; then
    if ! gtk-update-icon-cache -f -t "$HOME/.local/share/icons/Tela-circle-dark" > /dev/null 2>&1; then
        echo -e "${C_YELLOW}Could not refresh Tela-circle-dark icon cache.${C_RESET}"
    fi
fi

# ─── 7. Validation & Summary ──────────────────────────────────────────────────
print_header "Validating Umbriel & Noctalia Configurations"

if command -v umbriel &> /dev/null; then
    if umbriel config validate -c "$HOME/.config/umbriel/config.toml"; then
        echo -e "${C_GREEN}Umbriel configuration is valid.${C_RESET}"
    else
        echo -e "${C_YELLOW}umbriel config validate reported warnings/errors.${C_RESET}"
    fi
fi

if command -v noctalia &> /dev/null; then
    if noctalia config validate "$HOME/.local/state/noctalia/settings.toml"; then
        echo -e "${C_GREEN}Noctalia configuration is valid.${C_RESET}"
    else
        echo -e "${C_YELLOW}noctalia config validate reported warnings/errors.${C_RESET}"
    fi
fi

echo -e "\n${C_GREEN}Umbriel and Noctalia installation and configuration completed.${C_RESET}"
if [ ! -f "$WALLPAPER_PATH" ]; then
    echo -e "${C_YELLOW}Wallpaper not found at $WALLPAPER_PATH. Copy your wallpapers to $WALLPAPER_DIR (or set WALLPAPER_IMAGE in .env).${C_RESET}"
fi
echo -e "${C_DIM}Community widgets (noctalia/bongocat, nirusaki/clearclock) can be enabled in Noctalia Settings (Mod+C -> Plugins).${C_RESET}"
