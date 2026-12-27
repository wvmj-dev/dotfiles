#!/bin/bash
# MENU_DESC: Install common programs
# CATEGORY: PROGRAMS
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro

print_header "Installing common programs"

# Everything this module installs; installed ones with a newer version are offered at the
# end in a single question, following the update policy (see lib.sh)
OFFER=()

# GNOME apps: the bloatware removed on GNOME and GNOME Tweaks. Other desktops keep theirs
# (Simple Scan, for example, is the scanner app of Xfce).
GNOME=0
if gnome_only "the GNOME bloatware removal and GNOME Tweaks"; then
    GNOME=1
fi

# Debian enables only "main" (and non-free-firmware). Codecs and the Intel video driver are
# in contrib and non-free, Debian's counterpart of RPM Fusion: they are added to every Debian
# source (deb822 file or one-line sources.list), keeping a one-time backup. This only adds
# components, so it runs in the only-missing mode too.
enable_debian_components() {
    local file updated
    for file in /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list; do
        [ -f "$file" ] || continue
        updated="$(mktemp)"
        sed -E \
            -e '/^Components:/ { / contrib( |$)/! s/$/ contrib/; / non-free( |$)/! s/$/ non-free/ }' \
            -e '/^deb(-src)?[[:space:]].*\/debian/ { / contrib( |$)/! s/$/ contrib/; / non-free( |$)/! s/$/ non-free/ }' \
            "$file" > "$updated"
        if cmp -s "$file" "$updated"; then
            echo -e "${C_YELLOW}contrib and non-free already enabled in $file.${C_RESET}"
        else
            if [ ! -f "$file.bak" ]; then
                sudo cp -a "$file" "$file.bak"
            fi
            sudo install -m 0644 "$updated" "$file"
            echo "Enabled contrib and non-free in $file (backup: $file.bak)"
        fi
        rm -f "$updated"
    done
}

apt_has() {
    apt-cache show "$1" > /dev/null 2>&1
}

if is_apt; then
    print_header "Removing LibreOffice and GNOME bloatware"
    if only_missing; then
        keep_existing "every installed program (nothing is removed)"
    else
        # On Ubuntu, metapackages such as ubuntu-desktop depend on some of these. Removing one
        # would take the metapackage along, and a later 'apt autoremove' would strip the desktop.
        # So each installed package is simulated first and kept if apt would remove anything
        # beyond this list.
        REMOVE=('libreoffice*')
        if [ "$GNOME" -eq 1 ]; then
            REMOVE+=(yelp gnome-tour malcontent malcontent-gui gnome-contacts simple-scan)
        fi
        # dpkg-query exits 1 when one of the names is not in the dpkg database (never installed,
        # or purged by a previous run); that is the expected "not installed" case.
        mapfile -t bloatware < <({ dpkg-query -W -f='${Package} ${db:Status-Status}\n' "${REMOVE[@]}" 2>/dev/null \
            || [ $? -eq 1 ]; } | awk '$2 == "installed" { print $1 }')
        removable=()
        for pkg in "${bloatware[@]}"; do
            # grep exits 1 when nothing beyond the list would be removed, which is the good case
            extra="$(apt-get -s remove "$pkg" | awk '/^Remv /{ print $2 }' \
                | grep -vxF -f <(printf '%s\n' "${bloatware[@]}") || true)"
            if [ -z "$extra" ]; then
                removable+=("$pkg")
            else
                echo -e "${C_YELLOW}Keeping $pkg: removing it would also remove $(echo "$extra" | tr '\n' ' ')${C_RESET}"
            fi
        done
        if [ ${#removable[@]} -gt 0 ]; then
            sudo apt-get remove -y --purge "${removable[@]}"
        else
            echo -e "${C_YELLOW}Nothing to remove.${C_RESET}"
        fi
    fi

    if is_debian; then
        print_header "Enabling Debian contrib and non-free"
        enable_debian_components
    fi

    sudo apt update

    print_header "Installing multimedia codecs"
    CODEC_PKGS=(libavcodec-extra)
    # ubuntu-restricted-extras only exists on Ubuntu and its derivatives. It pulls the
    # Microsoft core fonts installer, whose EULA dialog would block an unattended run,
    # so the acceptance is preseeded.
    if [[ " ${ID:-} ${ID_LIKE:-} " == *" ubuntu "* ]]; then
        echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" \
            | sudo debconf-set-selections
        CODEC_PKGS+=(ubuntu-restricted-extras)
    fi
    install_missing_packages "${CODEC_PKGS[@]}"
    OFFER+=("${CODEC_PKGS[@]}")

    # ─── Selecao de Pacotes por Secao (Ubuntu/Debian) ─────────────────────────
    TLDR="tldr"
    if is_debian; then
        TLDR="tealdeer"
    fi

    PACKAGES=()

    select_items "1. Ferramentas de CLI e Terminal" \
        "zsh|zsh|Shell Zsh|$(pkg_installed_flag zsh)" \
        "git|git|Controle de versao Git|$(pkg_installed_flag git)" \
        "gh|GitHub CLI (gh)|CLI oficial do GitHub|$(pkg_installed_flag gh)" \
        "fzf|fzf|Busca fuzzy no terminal|$(pkg_installed_flag fzf)" \
        "htop|htop|Monitor interativo de processos|$(pkg_installed_flag htop)" \
        "bat|bat|cat com destaque de sintaxe|$(pkg_installed_flag bat)" \
        "zoxide|zoxide|Navegacao rapida de diretorios|$(pkg_installed_flag zoxide)" \
        "$TLDR|tldr ($TLDR)|Paginas de ajuda resumidas|$(pkg_installed_flag "$TLDR")" \
        "curl|curl|Transferencia de dados via URL|$(pkg_installed_flag curl)" \
        "wget|wget|Download de arquivos via CLI|$(pkg_installed_flag wget)" \
        "fonts-powerline|fonts-powerline|Fontes com simbolos Powerline|$(pkg_installed_flag fonts-powerline)"
    PACKAGES+=("${SELECTED_ITEMS[@]}")

    GUI_OPTIONS=(
        "vlc|VLC|Player multimidia completo|$(pkg_installed_flag vlc)|1"
        "mpv|mpv|Player de video leve|$(pkg_installed_flag mpv)|0"
        "totem|Totem|Player de video classico do GNOME|$(pkg_installed_flag totem)|0"
        "tilix|Tilix|Terminal com divisao de paineis|$(pkg_installed_flag tilix)|1"
        "gimp|GIMP|Editor de imagens|$(pkg_installed_flag gimp)|1"
        "obs-studio|OBS Studio|Gravacao de tela e transmissao|$(pkg_installed_flag obs-studio)|1"
        "evince|Evince|Leitor de PDF do GNOME|$(pkg_installed_flag evince)|0"
        "gnome-calculator|GNOME Calculator|Calculadora|$(pkg_installed_flag gnome-calculator)|0"
    )
    if apt_has showtime; then
        GUI_OPTIONS+=("showtime|Showtime|Player de video moderno do GNOME|$(pkg_installed_flag showtime)|0")
    fi
    if apt_has papers; then
        GUI_OPTIONS+=("papers|Papers|Leitor de PDF moderno do GNOME|$(pkg_installed_flag papers)|0")
    fi
    if apt_has loupe; then
        GUI_OPTIONS+=("loupe|Loupe|Visualizador de imagens do GNOME|$(pkg_installed_flag loupe)|0")
    fi
    if [ "$GNOME" -eq 1 ]; then
        GUI_OPTIONS+=(
            "gnome-tweaks|GNOME Tweaks|Ajustes avancados do GNOME|$(pkg_installed_flag gnome-tweaks)|1"
            "gnome-software-plugin-flatpak|GNOME Software Flatpak|Suporte a Flatpak na GNOME Software|$(pkg_installed_flag gnome-software-plugin-flatpak)|1"
        )
        # Ptyxis comes with Fedora but not with Debian 13 (gnome-terminal there), and the
        # keybinding, dock and app settings use it. Ubuntu 24.04 does not have it.
        if apt_has ptyxis; then
            GUI_OPTIONS+=("ptyxis|Ptyxis|Terminal moderno do GNOME|$(pkg_installed_flag ptyxis)|1")
        else
            echo -e "${C_YELLOW}Ptyxis is not in the apt repositories: Super+T and the dock's terminal will not work until it is installed.${C_RESET}"
        fi
    fi
    select_items "2. Aplicativos GUI e Midia" "${GUI_OPTIONS[@]}"
    PACKAGES+=("${SELECTED_ITEMS[@]}")

    select_items "3. Desenvolvimento e Linguagens" \
        "build-tools|Ferramentas de build|make, cmake, build-essential e libssl-dev|$(pkgs_all_installed_flag make cmake build-essential libssl-dev)|1" \
        "python|Python + pip|python3 e python3-pip|$(pkgs_all_installed_flag python3 python3-pip)|1" \
        "java|Java + Maven|default-jdk e maven|$(pkgs_all_installed_flag default-jdk maven)|1"
    for item in "${SELECTED_ITEMS[@]}"; do
        case "$item" in
            build-tools) PACKAGES+=(make cmake build-essential libssl-dev) ;;
            python)      PACKAGES+=(python3 python3-pip) ;;
            java)        PACKAGES+=(default-jdk maven) ;;
        esac
    done

    select_items "4. Bancos de Dados e Containers" \
        "mariadb-server|MariaDB|Servidor MariaDB|$(pkg_installed_flag mariadb-server)" \
        "sqlite3|SQLite|Banco de dados SQLite 3|$(pkg_installed_flag sqlite3)" \
        "postgresql|PostgreSQL|Servidor PostgreSQL|$(pkg_installed_flag postgresql)" \
        "podman|Podman|Engine de containers sem daemon|$(pkg_installed_flag podman)" \
        "flatpak|Flatpak|Gerenciador de apps Flatpak|$(pkg_installed_flag flatpak)"
    PACKAGES+=("${SELECTED_ITEMS[@]}")

    if [ ${#PACKAGES[@]} -gt 0 ]; then
        print_header "Installing selected APT packages"
        install_missing_packages "${PACKAGES[@]}"
        OFFER+=("${PACKAGES[@]}")
    else
        echo -e "${C_YELLOW}Nenhum pacote selecionado para instalacao.${C_RESET}"
    fi

elif is_dnf; then
    print_header "Removing LibreOffice and GNOME bloatware"
    if only_missing; then
        keep_existing "every installed program (nothing is removed)"
    else
        # Only installed packages reach dnf, so reruns are no-ops and real failures stay visible.
        # 'malcontent' itself is kept: gnome-control-center (and so gnome-shell) depends on it.
        # Its GUI, malcontent-control, is safe to remove.
        REMOVE=('libreoffice*')
        if [ "$GNOME" -eq 1 ]; then
            REMOVE+=(yelp gnome-tour malcontent-control gnome-contacts simple-scan)
        fi
        mapfile -t bloatware < <(rpm -qa --qf '%{NAME}\n' "${REMOVE[@]}" | sort -u)
        if [ ${#bloatware[@]} -gt 0 ]; then
            sudo dnf remove -y "${bloatware[@]}"
        else
            echo -e "${C_YELLOW}Nothing to remove.${C_RESET}"
        fi
    fi

    print_header "Enabling RPM Fusion"
    if ! rpm -q rpmfusion-free-release rpmfusion-nonfree-release &>/dev/null; then
        fedora_version="$(rpm -E %fedora)"
        sudo dnf install -y \
            "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${fedora_version}.noarch.rpm" \
            "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${fedora_version}.noarch.rpm"
    else
        echo -e "${C_YELLOW}RPM Fusion already enabled.${C_RESET}"
    fi

    print_header "Installing multimedia codecs"
    # RPM Fusion howto: the full ffmpeg replaces ffmpeg-free and the libav*-free libraries.
    sudo dnf install -y --allowerasing ffmpeg
    OFFER+=(ffmpeg)
    sudo dnf install -y @multimedia --setopt=install_weak_deps=False --exclude=PackageKit-gstreamer-plugin

    # ─── Selecao de Pacotes por Secao (Fedora) ────────────────────────────────
    # Fedora ships Flatpak support inside gnome-software (no separate plugin package).
    # util-linux-script provides 'script', which app.sh uses to log --all runs.
    PACKAGES=()

    select_items "1. Ferramentas de CLI e Terminal" \
        "zsh|zsh|Shell Zsh|$(pkg_installed_flag zsh)" \
        "git|git|Controle de versao Git|$(pkg_installed_flag git)" \
        "gh|GitHub CLI (gh)|CLI oficial do GitHub|$(pkg_installed_flag gh)" \
        "fzf|fzf|Busca fuzzy no terminal|$(pkg_installed_flag fzf)" \
        "htop|htop|Monitor interativo de processos|$(pkg_installed_flag htop)" \
        "bat|bat|cat com destaque de sintaxe|$(pkg_installed_flag bat)" \
        "eza|eza|Listagem moderna de arquivos|$(pkg_installed_flag eza)" \
        "zoxide|zoxide|Navegacao rapida de diretorios|$(pkg_installed_flag zoxide)" \
        "tldr|tldr|Paginas de ajuda resumidas|$(pkg_installed_flag tldr)" \
        "curl|curl|Transferencia de dados via URL|$(pkg_installed_flag curl)" \
        "wget|wget|Download de arquivos via CLI|$(pkg_installed_flag wget)" \
        "util-linux-script|util-linux-script|Comando script (log do --all)|$(pkg_installed_flag util-linux-script)" \
        "powerline-fonts|powerline-fonts|Fontes com simbolos Powerline|$(pkg_installed_flag powerline-fonts)"
    PACKAGES+=("${SELECTED_ITEMS[@]}")

    GUI_OPTIONS=(
        "vlc|VLC|Player multimidia completo|$(pkg_installed_flag vlc)|1"
        "mpv|mpv|Player de video leve|$(pkg_installed_flag mpv)|0"
        "totem|Totem|Player de video classico do GNOME|$(pkg_installed_flag totem)|0"
        "showtime|Showtime|Player de video moderno do GNOME|$(pkg_installed_flag showtime)|0"
        "tilix|Tilix|Terminal com divisao de paineis|$(pkg_installed_flag tilix)|1"
        "ptyxis|Ptyxis|Terminal moderno do GNOME|$(pkg_installed_flag ptyxis)|0"
        "gimp|GIMP|Editor de imagens|$(pkg_installed_flag gimp)|1"
        "obs-studio|OBS Studio|Gravacao de tela e transmissao|$(pkg_installed_flag obs-studio)|1"
        "evince|Evince|Leitor de PDF classico do GNOME|$(pkg_installed_flag evince)|0"
        "papers|Papers|Leitor de PDF moderno do GNOME|$(pkg_installed_flag papers)|0"
        "loupe|Loupe|Visualizador de imagens do GNOME|$(pkg_installed_flag loupe)|0"
        "gnome-calculator|GNOME Calculator|Calculadora|$(pkg_installed_flag gnome-calculator)|0"
    )
    if [ "$GNOME" -eq 1 ]; then
        GUI_OPTIONS+=("gnome-tweaks|GNOME Tweaks|Ajustes avancados do GNOME|$(pkg_installed_flag gnome-tweaks)|1")
    fi
    select_items "2. Aplicativos GUI e Midia" "${GUI_OPTIONS[@]}"
    PACKAGES+=("${SELECTED_ITEMS[@]}")

    select_items "3. Desenvolvimento e Linguagens" \
        "build-tools|Ferramentas de build|make, cmake, gcc, gcc-c++, openssl-devel e @development-tools|$(pkgs_all_installed_flag make cmake gcc gcc-c++ openssl-devel)|1" \
        "python|Python + pip|python3 e python3-pip|$(pkgs_all_installed_flag python3 python3-pip)|1" \
        "java|Java + Maven|java-25-openjdk-devel, java-latest-openjdk-devel e maven|$(pkgs_all_installed_flag java-25-openjdk-devel java-latest-openjdk-devel maven)|1"
    for item in "${SELECTED_ITEMS[@]}"; do
        case "$item" in
            build-tools) PACKAGES+=(make cmake gcc gcc-c++ openssl-devel @development-tools) ;;
            python)      PACKAGES+=(python3 python3-pip) ;;
            java)        PACKAGES+=(java-25-openjdk-devel java-latest-openjdk-devel maven) ;;
        esac
    done

    select_items "4. Bancos de Dados e Containers" \
        "mariadb-server|MariaDB|Servidor MariaDB|$(pkg_installed_flag mariadb-server)" \
        "sqlite|SQLite|Banco de dados SQLite|$(pkg_installed_flag sqlite)" \
        "postgresql-server|PostgreSQL|Servidor PostgreSQL|$(pkg_installed_flag postgresql-server)" \
        "podman|Podman|Engine de containers sem daemon|$(pkg_installed_flag podman)" \
        "flatpak|Flatpak|Gerenciador de apps Flatpak|$(pkg_installed_flag flatpak)"
    PACKAGES+=("${SELECTED_ITEMS[@]}")

    if [ ${#PACKAGES[@]} -gt 0 ]; then
        print_header "Installing selected DNF packages"
        install_missing_packages "${PACKAGES[@]}"
        OFFER+=("${PACKAGES[@]}")
    else
        echo -e "${C_YELLOW}Nenhum pacote selecionado para instalacao.${C_RESET}"
    fi
fi

# ─── Compressed swap in RAM (zram) ────────────────────────────────────────────
# Fedora turns zram on by default (zram-generator-defaults); Debian has only the disk swap.
# Half the RAM as zstd-compressed swap, used before the disk swap (priority 100), which stays
# as a reserve and for hibernation. The kernel settings are the ones for swap in RAM.
print_header "Compressed swap in RAM (zram)"

ZRAM_CONF="/etc/systemd/zram-generator.conf"
ZRAM_SYSCTL="/etc/sysctl.d/99-zram.conf"
ZRAM_CONF_TEXT='[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100
fs-type = swap'
ZRAM_SYSCTL_TEXT='vm.swappiness = 180
vm.page-cluster = 0
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125'

if is_dnf; then
    install_missing_packages zram-generator
    OFFER+=(zram-generator)
else
    install_missing_packages systemd-zram-generator
    OFFER+=(systemd-zram-generator)
fi

# $1: file, $2: content. Writes it only when it differs; in the only-missing mode an existing
# file is kept. Sets WROTE to 1 when the file was written. (Not a condition itself: set -e
# does not apply inside an 'if', and a failed write must stop the module.)
write_system_file() {
    local content
    WROTE=0
    if [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; then
        echo -e "${C_YELLOW}$1 already set.${C_RESET}"
        return 0
    fi
    if only_missing && [ -f "$1" ]; then
        keep_existing "$1"
        return 0
    fi
    content="$(mktemp)"
    printf '%s\n' "$2" > "$content"
    sudo install -D -m 0644 "$content" "$1"
    rm -f "$content"
    WROTE=1
    echo "Wrote $1"
}

write_system_file "$ZRAM_CONF" "$ZRAM_CONF_TEXT"
if [ "$WROTE" -eq 1 ]; then
    sudo systemctl daemon-reload
    if systemctl is-active --quiet systemd-zram-setup@zram0.service; then
        # Restarting would move everything in zram back to RAM or to disk: the new size and
        # algorithm apply on the next boot
        echo -e "${C_YELLOW}zram0 is already in use: the new settings apply after a reboot.${C_RESET}"
    else
        sudo systemctl start systemd-zram-setup@zram0.service
    fi
fi
write_system_file "$ZRAM_SYSCTL" "$ZRAM_SYSCTL_TEXT"
if [ "$WROTE" -eq 1 ]; then
    sudo sysctl --quiet --load "$ZRAM_SYSCTL"
fi

# ─── Hardware video acceleration (VA-API) ─────────────────────────────────────
print_header "Hardware video acceleration"
ensure_command lspci pciutils pciutils
gpus="$(lspci -nn | awk 'tolower($0) ~ /vga|3d|display/')"

if grep -q '\[1002:' <<< "$gpus"; then
    echo "AMD GPU detected."
    if is_dnf; then
        # RPM Fusion build with the codecs Fedora's Mesa leaves out (H.264, H.265).
        # The Vulkan "freeworld" swap is left out: its version often lags Fedora's Mesa.
        install_missing_packages mesa-va-drivers-freeworld
        OFFER+=(mesa-va-drivers-freeworld)
    else
        install_missing_packages mesa-va-drivers
        OFFER+=(mesa-va-drivers)
    fi
fi
if grep -q '\[8086:' <<< "$gpus"; then
    echo "Intel GPU detected."
    if is_dnf; then
        install_missing_packages intel-media-driver
        OFFER+=(intel-media-driver)
    else
        install_missing_packages intel-media-va-driver-non-free
        OFFER+=(intel-media-va-driver-non-free)
    fi
fi
if grep -q '\[10de:' <<< "$gpus"; then
    echo -e "${C_YELLOW}NVIDIA GPU detected: the proprietary driver is not installed automatically (it needs a kernel module signed for Secure Boot). See https://rpmfusion.org/Howto/NVIDIA${C_RESET}"
fi
if [ -z "$gpus" ]; then
    echo -e "${C_YELLOW}No GPU found by lspci. Skipping.${C_RESET}"
fi

if [ ${#OFFER[@]} -gt 0 ]; then
    offer_package_upgrades "04 - programas comuns" "${OFFER[@]}"
fi

if command -v flatpak &> /dev/null; then
    ensure_flathub
fi

echo -e "${C_GREEN}Programs installed.${C_RESET}"
