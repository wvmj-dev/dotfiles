#!/bin/bash
# MENU_DESC: Install GNOME Themes, Icons, GRUB & Plymouth
# CATEGORY: CUSTOMIZATION
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro
load_env

print_header "Installing Theme Dependencies"

# sassc compiles the Orchis CSS (GNOME only). inkscape/optipng are only used by the theme
# authors' asset render scripts, not by install.sh (Inkscape itself is a Flatpak).
# The plymouth packages provide plymouth-set-default-theme (plymouth-scripts on Fedora),
# the script plugin and the label plugin (needed to render text/prompts in themes).
THEME_DEPS=()
if is_gnome; then
    THEME_DEPS+=(sassc)
fi
if is_apt; then
    sudo apt update
    install_packages "10 - dependencias de temas" "${THEME_DEPS[@]}" plymouth plymouth-themes
elif is_dnf; then
    install_packages "10 - dependencias de temas" "${THEME_DEPS[@]}" plymouth plymouth-scripts plymouth-plugin-script plymouth-plugin-label
fi

ensure_command git git git

temp_dir=$(mktemp -d)
cleanup() { rm -rf "$temp_dir"; }
trap cleanup EXIT

# ─── GNOME Themes (Orchis, Tela Circle, Vimix) ────────────────────────────────
# Names must match style/gnome/dconf/desktop.ini (Orchis-Dark, Tela-circle-dark, Vimix-cursors),
# which module 11 applies.
print_header "Installing Orchis Theme, Tela Circle Icons & Vimix Cursors"

# name|repository|installed folder|where to look (theme or icon). Default install options:
# Orchis in the default color (Orchis, -Dark, -Light and their sizes), Tela Circle in the
# standard color (Tela-circle, -dark, -light), Vimix cursors.
THEMES=(
    "Orchis-theme|https://github.com/vinceliuice/Orchis-theme.git|Orchis-Dark|theme"
    "Tela-circle-icon-theme|https://github.com/vinceliuice/Tela-circle-icon-theme.git|Tela-circle-dark|icon"
    "Vimix-cursors|https://github.com/vinceliuice/Vimix-cursors.git|Vimix-cursors|icon"
)
if gnome_only "the GNOME themes"; then
    install_git_themes "Temas (GTK, icones e cursores)" "$temp_dir" "${THEMES[@]}"
fi

# ─── GRUB Configuration ───────────────────────────────────────────────────────
print_header "Configuring GRUB (Hidden + Theme)"

GRUB_CONF="/etc/default/grub"

# Backup only once, before the first change, so reruns keep the original file
backup_grub_conf() {
    if [ ! -f "${GRUB_CONF}.bak" ]; then
        sudo cp -a "$GRUB_CONF" "${GRUB_CONF}.bak"
    fi
}

# Replaces KEY=... in /etc/default/grub, or appends it when missing (Fedora has no GRUB_TIMEOUT_STYLE line)
set_grub_option() {
    if grep -q "^$1=" "$GRUB_CONF"; then
        sudo sed -i "s|^$1=.*|$1=$2|" "$GRUB_CONF"
    else
        echo "$1=$2" | sudo tee -a "$GRUB_CONF" > /dev/null
    fi
}

# Reads KEY=... from /etc/default/grub without surrounding quotes
get_grub_option() {
    sed -n "s/^$1=//p" "$GRUB_CONF" | tail -n 1 | sed "s/^[\"']//;s/[\"']\$//"
}

# GRUB theme "Atomic" from lfelipe1501/Atomic-GRUB2-Theme. Its upstream install.sh is
# interactive, writes to a fixed /tmp path, requires rsync and leaves Fedora's default
# GRUB_TERMINAL_OUTPUT="console" untouched, so we install the files directly.
GRUB_THEME_NAME="Atomic"
GRUB_THEME_REPO="https://github.com/lfelipe1501/Atomic-GRUB2-Theme.git"
if is_dnf; then
    GRUB_THEME_DIR="/boot/grub2/themes/$GRUB_THEME_NAME"
else
    GRUB_THEME_DIR="/boot/grub/themes/$GRUB_THEME_NAME"
fi
GRUB_THEME_FILE="$GRUB_THEME_DIR/theme.txt"

# Sparse clone: only the Atomic theme folder is downloaded
install_grub_theme_files() {
    rm -rf "${temp_dir:?}/grub-theme"
    git clone --depth=1 --filter=blob:none --sparse "$GRUB_THEME_REPO" "$temp_dir/grub-theme"
    git -C "$temp_dir/grub-theme" sparse-checkout set "$GRUB_THEME_NAME"
    sudo mkdir -p "$GRUB_THEME_DIR"
    sudo cp -r "$temp_dir/grub-theme/$GRUB_THEME_NAME/." "$GRUB_THEME_DIR/"
    record_version "grub-$GRUB_THEME_NAME" "$(git -C "$temp_dir/grub-theme" rev-parse --short=12 HEAD)"
}

if [ -f "$GRUB_CONF" ]; then
    grub_changed=0
    if only_missing; then
        keep_existing "the GRUB menu settings (timeout and style)"
    else
        backup_grub_conf
        # Hide GRUB but keep it ready
        set_grub_option GRUB_TIMEOUT 0
        set_grub_option GRUB_TIMEOUT_STYLE hidden
        # Plymouth only draws its theme with "splash" (Debian/Ubuntu) or "rhgb" (Fedora)
        # on the kernel command line. Fedora Workstation ships with "rhgb quiet", but Fedora
        # Minimal (Netinstall) often omits them; Debian's default is just "quiet".
        if is_debian && ! grep -qE '^GRUB_CMDLINE_LINUX_DEFAULT=".*\bsplash\b' "$GRUB_CONF"; then
            if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT="' "$GRUB_CONF"; then
                sudo sed -i -E 's/^(GRUB_CMDLINE_LINUX_DEFAULT="[^"]*)"/\1 splash"/' "$GRUB_CONF"
            else
                echo 'GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"' | sudo tee -a "$GRUB_CONF" > /dev/null
            fi
        elif is_dnf; then
            for karg in rhgb quiet; do
                if ! grep -qE "^GRUB_CMDLINE_LINUX=\".*\\b${karg}\\b" "$GRUB_CONF"; then
                    if grep -q '^GRUB_CMDLINE_LINUX=""$' "$GRUB_CONF"; then
                        sudo sed -i "s/^GRUB_CMDLINE_LINUX=\"\"$/GRUB_CMDLINE_LINUX=\"${karg}\"/" "$GRUB_CONF"
                    elif grep -q '^GRUB_CMDLINE_LINUX="' "$GRUB_CONF"; then
                        sudo sed -i -E "s/^(GRUB_CMDLINE_LINUX=\"[^\"]*)\"/\\1 ${karg}\"/" "$GRUB_CONF"
                    else
                        echo "GRUB_CMDLINE_LINUX=\"${karg}\"" | sudo tee -a "$GRUB_CONF" > /dev/null
                    fi
                fi
            done
        fi
        grub_changed=1
    fi

    existing_grub_theme="$(get_grub_option GRUB_THEME)"
    if only_missing && [ -n "$existing_grub_theme" ]; then
        keep_existing "the GRUB theme already configured ($existing_grub_theme)"
    else
        # /boot/grub2 is mode 700 (root) on Fedora, so check the theme file with sudo
        grub_theme_installed=0
        if sudo test -f "$GRUB_THEME_FILE"; then
            grub_theme_installed=1
        fi

        if [ "$grub_theme_installed" -eq 0 ]; then
            echo "Installing GRUB theme ($GRUB_THEME_NAME)..."
            install_grub_theme_files
            grub_changed=1
        else
            latest="$(remote_git_head "$GRUB_THEME_REPO")"
            current="$(recorded_version "grub-$GRUB_THEME_NAME")"
            if [ -n "$latest" ] && [ "$current" != "$latest" ] \
                && confirm_updates "Tema do GRUB" "$GRUB_THEME_NAME $current -> $latest"; then
                echo "Updating GRUB theme ($GRUB_THEME_NAME)..."
                install_grub_theme_files
                grub_changed=1
            else
                echo -e "${C_YELLOW}GRUB theme $GRUB_THEME_NAME is installed.${C_RESET}"
            fi
        fi

        # Fedora defaults to GRUB_TERMINAL_OUTPUT="console", which forces text mode and
        # makes grub2-mkconfig ignore GRUB_THEME. Graphical themes require gfxterm.
        if [ "$existing_grub_theme" != "$GRUB_THEME_FILE" ] \
            || [ "$(get_grub_option GRUB_TERMINAL_OUTPUT)" != "gfxterm" ]; then
            backup_grub_conf
            set_grub_option GRUB_THEME "\"$GRUB_THEME_FILE\""
            set_grub_option GRUB_TERMINAL_OUTPUT '"gfxterm"'
            grub_changed=1
        fi
    fi

    if [ "$grub_changed" -eq 1 ]; then
        echo "Updating GRUB..."
        if is_apt; then
            sudo update-grub
        elif is_dnf; then
            # Fedora 34+: /boot/efi/EFI/fedora/grub.cfg is a stub that chains to this file.
            # Never write the full config over that stub.
            sudo grub2-mkconfig -o /boot/grub2/grub.cfg
        fi
    fi
else
    echo -e "${C_YELLOW}$GRUB_CONF not found (systemd-boot?). Skipping GRUB.${C_RESET}"
fi

# ─── Plymouth Configuration ───────────────────────────────────────────────────
# Boot splash "deus_ex" from adi1090x/plymouth-themes (pack_2). It is a script theme,
# hence the plymouth script plugin installed above.
PLYMOUTH_THEME="deus_ex"
PLYMOUTH_PACK="pack_2"
print_header "Configuring Plymouth ($PLYMOUTH_THEME)"

# Fedora and Debian ship plymouth-set-default-theme (on Debian in /usr/sbin, outside a normal
# user's PATH; the theme lives in plymouthd.conf there); Ubuntu manages it as an alternative.
plymouth_tool() {
    local tool
    tool="$(command -v plymouth-set-default-theme)" || tool=""
    if [ -z "$tool" ] && [ -x /usr/sbin/plymouth-set-default-theme ]; then
        tool=/usr/sbin/plymouth-set-default-theme
    fi
    echo "$tool"
}

current_plymouth_theme() {
    if [ -n "$(plymouth_tool)" ]; then
        "$(plymouth_tool)"
    else
        basename "$(dirname "$(readlink -f /usr/share/plymouth/themes/default.plymouth)")"
    fi
}

set_plymouth_theme() {
    if [ -n "$(plymouth_tool)" ]; then
        # -R rebuilds the initramfs (dracut on Fedora, update-initramfs on Debian), which is
        # where the splash is loaded from
        sudo "$(plymouth_tool)" -R "$1"
    else
        local file="/usr/share/plymouth/themes/$1/$1.plymouth"
        sudo update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth "$file" 100
        sudo update-alternatives --set default.plymouth "$file"
        sudo update-initramfs -u
    fi
}

PLYMOUTH_REPO="https://github.com/adi1090x/plymouth-themes.git"

# Sparse clone: only this theme's folder is downloaded (a few MB, not the whole collection)
install_plymouth_files() {
    rm -rf "${temp_dir:?}/plymouth-themes"
    git clone --depth=1 --filter=blob:none --sparse "$PLYMOUTH_REPO" "$temp_dir/plymouth-themes"
    git -C "$temp_dir/plymouth-themes" sparse-checkout set "$PLYMOUTH_PACK/$PLYMOUTH_THEME"
    sudo mkdir -p "/usr/share/plymouth/themes/$PLYMOUTH_THEME"
    sudo cp -r "$temp_dir/plymouth-themes/$PLYMOUTH_PACK/$PLYMOUTH_THEME/." "/usr/share/plymouth/themes/$PLYMOUTH_THEME/"
    record_version "plymouth-$PLYMOUTH_THEME" "$(git -C "$temp_dir/plymouth-themes" rev-parse --short=12 HEAD)"
}

if only_missing && [ "$(current_plymouth_theme)" != "$PLYMOUTH_THEME" ]; then
    keep_existing "the current boot splash ($(current_plymouth_theme))"
elif [ "$(current_plymouth_theme)" != "$PLYMOUTH_THEME" ]; then
    if [ ! -d "/usr/share/plymouth/themes/$PLYMOUTH_THEME" ]; then
        install_plymouth_files
    fi
    set_plymouth_theme "$PLYMOUTH_THEME"
else
    latest="$(remote_git_head "$PLYMOUTH_REPO")"
    current="$(recorded_version "plymouth-$PLYMOUTH_THEME")"
    if [ -n "$latest" ] && [ "$current" != "$latest" ] \
        && confirm_updates "Tela de boot (Plymouth)" "$PLYMOUTH_THEME $current -> $latest"; then
        install_plymouth_files
        set_plymouth_theme "$PLYMOUTH_THEME"
    else
        echo -e "${C_YELLOW}Plymouth theme $PLYMOUTH_THEME is active.${C_RESET}"
    fi
fi

echo -e "${C_GREEN}Themes, Icons, GRUB and Plymouth configured.${C_RESET}"
