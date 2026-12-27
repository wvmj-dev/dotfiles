#!/bin/bash
# MENU_DESC: Minimal Netinstall: base & lean GNOME setup
# CATEGORY: MINIMAL GNOME
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro
load_env

# In unattended --all on a machine already running another desktop (KDE, Xfce, Umbriel...),
# do not install GNOME or switch the display manager behind the user's back.
if [ "${DOTFILES_RUN_ALL:-0}" = "1" ] && [ -n "${XDG_CURRENT_DESKTOP:-}" ] && ! is_gnome; then
    echo -e "${C_YELLOW}Non-GNOME desktop detected (${XDG_CURRENT_DESKTOP}): skipping Minimal GNOME setup in --all.${C_RESET}"
    exit 0
fi

# Avoid weak dependencies / recommended bloat for a lean Netinstall base + GNOME setup
NO_WEAK_DEPS=1

print_header "Minimal (Netinstall) + GNOME Enxuto"
if is_dnf; then
    echo -e "${C_DIM}Usando dnf com --setopt=install_weak_deps=False para evitar dependencias fracas.${C_RESET}"
    GDM_PKG="gdm"
    GDM_SVC="gdm"
else
    echo -e "${C_DIM}Usando apt com --no-install-recommends para evitar pacotes recomendados desnecessarios.${C_RESET}"
    GDM_PKG="gdm3"
    GDM_SVC="gdm3"
fi

# On Debian Netinstall, hardware firmware packages require non-free-firmware (and contrib/non-free
# may still be absent). Ensure non-free-firmware is enabled with a one-time backup.
ensure_debian_firmware_component() {
    local file updated
    for file in /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list; do
        [ -f "$file" ] || continue
        updated="$(mktemp)"
        sed -E \
            -e '/^Components:/ { / non-free-firmware( |$)/! s/$/ non-free-firmware/ }' \
            -e '/^deb(-src)?[[:space:]].*\/debian/ { / non-free-firmware( |$)/! s/$/ non-free-firmware/ }' \
            "$file" > "$updated"
        if ! cmp -s "$file" "$updated"; then
            if [ ! -f "$file.bak" ]; then
                sudo cp -a "$file" "$file.bak"
            fi
            sudo install -m 0644 "$updated" "$file"
            echo "Enabled non-free-firmware in $file (backup: $file.bak)"
        fi
        rm -f "$updated"
    done
}

apt_has() {
    apt-cache show "$1" > /dev/null 2>&1
}

if is_apt; then
    if is_debian; then
        ensure_debian_firmware_component
    fi
    sudo apt-get update
fi

gdm_preinstalled=0
if installed_package "$GDM_PKG" > /dev/null 2>&1; then
    gdm_preinstalled=1
fi

PACKAGES=()
gnome_core_selected=0

if is_dnf; then
    # ─── A. Sistema, Rede, Audio, Firmware e Energia (Fedora) ─────────────────
    # Fedora packages PipeWire's PulseAudio layer as pipewire-pulseaudio (not pipewire-pulse).
    # gnome-bluetooth is only a weak dependency of gnome-shell, so it is listed explicitly here.
    select_items "A. Sistema, Rede, Audio, Firmware e Energia" \
        "firmware|linux-firmware|Firmware e drivers de hardware|$(pkg_installed_flag linux-firmware)|1" \
        "wifi|NetworkManager-wifi|Suporte a redes Wi-Fi|$(pkg_installed_flag NetworkManager-wifi)|1" \
        "openvpn|OpenVPN (NM + GNOME)|NetworkManager-openvpn, plugin GNOME e openvpn|$(pkgs_all_installed_flag NetworkManager-openvpn NetworkManager-openvpn-gnome openvpn)|1" \
        "bluetooth|Bluetooth (bluez + GNOME)|bluez, bluez-tools e gnome-bluetooth|$(pkgs_all_installed_flag bluez bluez-tools gnome-bluetooth)|1" \
        "pipewire|Audio (PipeWire)|pipewire, wireplumber, pipewire-pulseaudio e pipewire-alsa|$(pkgs_all_installed_flag pipewire wireplumber pipewire-pulseaudio pipewire-alsa)|1" \
        "camera|Webcam (PipeWire)|pipewire-plugin-libcamera (webcam em navegadores/OBS)|$(pkg_installed_flag pipewire-plugin-libcamera)|0" \
        "power|Energia|power-profiles-daemon (perfis de energia)|$(pkg_installed_flag power-profiles-daemon)|1"

    for item in "${SELECTED_ITEMS[@]}"; do
        case "$item" in
            firmware)  PACKAGES+=(linux-firmware) ;;
            wifi)      PACKAGES+=(NetworkManager-wifi) ;;
            openvpn)   PACKAGES+=(NetworkManager-openvpn NetworkManager-openvpn-gnome openvpn) ;;
            bluetooth) PACKAGES+=(bluez bluez-tools gnome-bluetooth) ;;
            pipewire)  PACKAGES+=(pipewire wireplumber pipewire-pulseaudio pipewire-alsa) ;;
            camera)    PACKAGES+=(pipewire-plugin-libcamera) ;;
            power)     PACKAGES+=(power-profiles-daemon) ;;
        esac
    done

    # ─── B. Interface Grafica (GNOME Minimo Core - Fedora) ────────────────────
    # gnome-keyring, gnome-keyring-pam and ibus are omitted when install_weak_deps=False;
    # including them keeps Wi-Fi/app passwords and ABNT2/emoji input working.
    select_items "B. Interface Grafica (GNOME Minimo Core)" \
        "gnome-core|GNOME Core + GDM|gnome-shell, gdm, nautilus, control-center, portal, keyring e ibus|$(pkgs_all_installed_flag gnome-shell gdm nautilus gnome-control-center xdg-desktop-portal-gnome gnome-keyring gnome-keyring-pam ibus)|1" \
        "ptyxis|Ptyxis|Terminal padrao moderno do GNOME|$(pkg_installed_flag ptyxis)|1" \
        "gvfs|GVFS (MTP/SMB/FUSE)|Lixeira, Android (MTP), rede (SMB) e gvfs-fuse|$(pkgs_all_installed_flag gvfs gvfs-mtp gvfs-smb gvfs-fuse)|1" \
        "thumbnails|Miniaturas no Nautilus|glycin-thumbnailer e gst-thumbnailers|$(pkgs_all_installed_flag glycin-thumbnailer gst-thumbnailers)|0" \
        "fonts|Fontes Adwaita + Emoji|adwaita-fonts-all e google-noto-color-emoji-fonts|$(pkgs_all_installed_flag adwaita-fonts-all google-noto-color-emoji-fonts)|1" \
        "gui-deps|Deps da GUI do dotfiles|python3-gobject, libadwaita e vte291-gtk4 (./app.sh --gui)|$(pkgs_all_installed_flag python3-gobject libadwaita vte291-gtk4)|0"

    for item in "${SELECTED_ITEMS[@]}"; do
        case "$item" in
            gnome-core)
                gnome_core_selected=1
                PACKAGES+=(gnome-shell gdm nautilus gnome-control-center xdg-desktop-portal-gnome gnome-keyring gnome-keyring-pam ibus)
                ;;
            ptyxis)     PACKAGES+=(ptyxis) ;;
            gvfs)       PACKAGES+=(gvfs gvfs-mtp gvfs-smb gvfs-fuse) ;;
            thumbnails) PACKAGES+=(glycin-thumbnailer gst-thumbnailers) ;;
            fonts)      PACKAGES+=(adwaita-fonts-all google-noto-color-emoji-fonts) ;;
            gui-deps)   PACKAGES+=(python3-gobject libadwaita vte291-gtk4) ;;
        esac
    done

    # ─── C. Utilitarios e Apps Basicos do GNOME (Fedora) ──────────────────────
    select_items "C. Utilitarios e Apps Basicos do GNOME" \
        "evince|Evince|Leitor de PDF classico do GNOME|$(pkg_installed_flag evince)|1" \
        "papers|Papers|Leitor de PDF moderno do GNOME|$(pkg_installed_flag papers)|0" \
        "loupe|Loupe|Visualizador de imagens do GNOME|$(pkg_installed_flag loupe)|1" \
        "gnome-calculator|GNOME Calculator|Calculadora|$(pkg_installed_flag gnome-calculator)|1" \
        "mpv|mpv|Player de video leve|$(pkg_installed_flag mpv)|1" \
        "totem|Totem|Player de video classico do GNOME|$(pkg_installed_flag totem)|1" \
        "showtime|Showtime|Player de video moderno do GNOME|$(pkg_installed_flag showtime)|0" \
        "gnome-text-editor|GNOME Text Editor|Editor de texto simples|$(pkg_installed_flag gnome-text-editor)|0" \
        "gnome-disk-utility|GNOME Disks|Gerenciador de discos, particoes e LUKS|$(pkg_installed_flag gnome-disk-utility)|0" \
        "file-roller|File Roller|Gerenciador de arquivos compactados|$(pkg_installed_flag file-roller)|0" \
        "gnome-software|GNOME Software|Loja grafica de aplicativos (com suporte a Flatpak)|$(pkg_installed_flag gnome-software)|0"

    for item in "${SELECTED_ITEMS[@]}"; do
        PACKAGES+=("$item")
    done

elif is_apt; then
    # ─── A. Sistema, Rede, Audio, Firmware e Energia (Debian/Ubuntu) ──────────
    if is_debian; then
        FW_PKGS=(firmware-linux firmware-misc-nonfree firmware-iwlwifi)
        FW_DESC="firmware-linux, firmware-misc-nonfree e firmware-iwlwifi"
    else
        FW_PKGS=(linux-firmware)
        FW_DESC="Firmware e drivers de hardware (linux-firmware)"
    fi

    select_items "A. Sistema, Rede, Audio, Firmware e Energia" \
        "firmware|Firmware de hardware|$FW_DESC|$(pkgs_all_installed_flag "${FW_PKGS[@]}")|1" \
        "wifi|NetworkManager + Wi-Fi|network-manager e wpasupplicant|$(pkgs_all_installed_flag network-manager wpasupplicant)|1" \
        "openvpn|OpenVPN (NM + GNOME)|network-manager-openvpn, plugin GNOME e openvpn|$(pkgs_all_installed_flag network-manager-openvpn network-manager-openvpn-gnome openvpn)|1" \
        "bluetooth|Bluetooth (bluez + GNOME)|bluez, bluez-tools e gnome-bluetooth-sendto|$(pkgs_all_installed_flag bluez bluez-tools gnome-bluetooth-sendto)|1" \
        "pipewire|Audio (PipeWire)|pipewire, wireplumber, pipewire-pulse e pipewire-alsa|$(pkgs_all_installed_flag pipewire wireplumber pipewire-pulse pipewire-alsa)|1" \
        "camera|Webcam (PipeWire)|pipewire-libcamera (webcam em navegadores/OBS)|$(pkg_installed_flag pipewire-libcamera)|0" \
        "power|Energia|power-profiles-daemon (perfis de energia)|$(pkg_installed_flag power-profiles-daemon)|1"

    for item in "${SELECTED_ITEMS[@]}"; do
        case "$item" in
            firmware)  PACKAGES+=("${FW_PKGS[@]}") ;;
            wifi)      PACKAGES+=(network-manager wpasupplicant) ;;
            openvpn)   PACKAGES+=(network-manager-openvpn network-manager-openvpn-gnome openvpn) ;;
            bluetooth) PACKAGES+=(bluez bluez-tools gnome-bluetooth-sendto) ;;
            pipewire)  PACKAGES+=(pipewire wireplumber pipewire-pulse pipewire-alsa) ;;
            camera)    PACKAGES+=(pipewire-libcamera) ;;
            power)     PACKAGES+=(power-profiles-daemon) ;;
        esac
    done

    # ─── B. Interface Grafica (GNOME Minimo Core - Debian/Ubuntu) ─────────────
    CORE_OPTIONS=(
        "gnome-core|GNOME Core + GDM|gnome-shell, gdm3, nautilus, control-center, portal, keyring e ibus|$(pkgs_all_installed_flag gnome-shell gdm3 nautilus gnome-control-center xdg-desktop-portal-gnome gnome-keyring libpam-gnome-keyring ibus)|1"
    )
    if apt_has ptyxis; then
        CORE_OPTIONS+=("ptyxis|Ptyxis|Terminal padrao moderno do GNOME|$(pkg_installed_flag ptyxis)|1")
    fi
    CORE_OPTIONS+=(
        "gvfs|GVFS (MTP/SMB/FUSE)|gvfs, gvfs-backends e gvfs-fuse|$(pkgs_all_installed_flag gvfs gvfs-backends gvfs-fuse)|1"
        "thumbnails|Miniaturas de video|ffmpegthumbnailer para o Nautilus|$(pkg_installed_flag ffmpegthumbnailer)|0"
        "fonts|Fontes GNOME + Emoji|fonts-cantarell, fonts-inter e fonts-noto-color-emoji|$(pkgs_all_installed_flag fonts-cantarell fonts-inter fonts-noto-color-emoji)|1"
        "gui-deps|Deps da GUI do dotfiles|python3-gi, gir1.2-adw-1 e gir1.2-vte-3.91 (./app.sh --gui)|$(pkgs_all_installed_flag python3-gi gir1.2-adw-1 gir1.2-vte-3.91)|0"
    )

    select_items "B. Interface Grafica (GNOME Minimo Core)" "${CORE_OPTIONS[@]}"

    for item in "${SELECTED_ITEMS[@]}"; do
        case "$item" in
            gnome-core)
                gnome_core_selected=1
                PACKAGES+=(gnome-shell gdm3 nautilus gnome-control-center xdg-desktop-portal-gnome gnome-keyring libpam-gnome-keyring ibus)
                ;;
            ptyxis)     PACKAGES+=(ptyxis) ;;
            gvfs)       PACKAGES+=(gvfs gvfs-backends gvfs-fuse) ;;
            thumbnails) PACKAGES+=(ffmpegthumbnailer) ;;
            fonts)      PACKAGES+=(fonts-cantarell fonts-inter fonts-noto-color-emoji) ;;
            gui-deps)   PACKAGES+=(python3-gi gir1.2-adw-1 gir1.2-vte-3.91) ;;
        esac
    done

    # ─── C. Utilitarios e Apps Basicos do GNOME (Debian/Ubuntu) ───────────────
    APP_OPTIONS=(
        "evince|Evince|Leitor de PDF classico do GNOME|$(pkg_installed_flag evince)|1"
    )
    if apt_has papers; then
        APP_OPTIONS+=("papers|Papers|Leitor de PDF moderno do GNOME|$(pkg_installed_flag papers)|0")
    fi
    if apt_has loupe; then
        APP_OPTIONS+=("loupe|Loupe|Visualizador de imagens do GNOME|$(pkg_installed_flag loupe)|1")
    fi
    APP_OPTIONS+=(
        "gnome-calculator|GNOME Calculator|Calculadora|$(pkg_installed_flag gnome-calculator)|1"
        "mpv|mpv|Player de video leve|$(pkg_installed_flag mpv)|1"
        "totem|Totem|Player de video classico do GNOME|$(pkg_installed_flag totem)|1"
    )
    if apt_has showtime; then
        APP_OPTIONS+=("showtime|Showtime|Player de video moderno do GNOME|$(pkg_installed_flag showtime)|0")
    fi
    APP_OPTIONS+=(
        "gnome-text-editor|GNOME Text Editor|Editor de texto simples|$(pkg_installed_flag gnome-text-editor)|0"
        "gnome-disk-utility|GNOME Disks|Gerenciador de discos, particoes e LUKS|$(pkg_installed_flag gnome-disk-utility)|0"
        "file-roller|File Roller|Gerenciador de arquivos compactados|$(pkg_installed_flag file-roller)|0"
        "gnome-software|GNOME Software|Loja grafica de aplicativos (com suporte a Flatpak)|$(pkgs_all_installed_flag gnome-software gnome-software-plugin-flatpak)|0"
    )

    select_items "C. Utilitarios e Apps Basicos do GNOME" "${APP_OPTIONS[@]}"

    for item in "${SELECTED_ITEMS[@]}"; do
        if [ "$item" = "gnome-software" ]; then
            PACKAGES+=(gnome-software gnome-software-plugin-flatpak)
        else
            PACKAGES+=("$item")
        fi
    done
fi

if [ ${#PACKAGES[@]} -gt 0 ]; then
    print_header "Instalando pacotes selecionados (modo enxuto)"
    install_packages "18 - Minimal e GNOME enxuto" "${PACKAGES[@]}"
else
    echo -e "${C_YELLOW}Nenhum pacote selecionado para instalacao.${C_RESET}"
fi

# ─── Ativacao do boot grafico (GDM + graphical.target) ────────────────────────
if [ "$gnome_core_selected" -eq 1 ] && installed_package "$GDM_PKG" > /dev/null 2>&1; then
    print_header "Ativando boot grafico ($GDM_SVC)"
    if only_missing && [ "$gdm_preinstalled" -eq 1 ]; then
        keep_existing "the display manager and default systemd target"
    else
        dm_link="/etc/systemd/system/display-manager.service"
        if systemctl is-enabled --quiet "$GDM_SVC" 2> /dev/null; then
            echo -e "${C_YELLOW}$GDM_SVC service is already enabled.${C_RESET}"
        elif [ -L "$dm_link" ]; then
            current_dm="$(basename "$(readlink -f "$dm_link")")"
            if only_missing || [ ! -t 0 ] || [ "${DOTFILES_RUN_ALL:-0}" = "1" ]; then
                echo -e "${C_YELLOW}Another display manager is already enabled ($current_dm). Keeping it (run 'sudo systemctl enable --force $GDM_SVC' to switch).${C_RESET}"
            else
                answer=""
                read -r -p "  Outro gerenciador de login esta ativo ($current_dm). Trocar para $GDM_SVC? [s/N] " answer || answer=""
                if [[ "$answer" =~ ^[sSyY]$ ]]; then
                    sudo systemctl enable --force "$GDM_SVC"
                    echo -e "${C_GREEN}Switched display manager to $GDM_SVC.${C_RESET}"
                else
                    echo -e "${C_YELLOW}Keeping $current_dm.${C_RESET}"
                fi
            fi
        else
            sudo systemctl enable "$GDM_SVC"
            echo -e "${C_GREEN}Enabled $GDM_SVC service.${C_RESET}"
        fi

        current_target="$(systemctl get-default 2> /dev/null || true)"
        if [ "$current_target" = "graphical.target" ]; then
            echo -e "${C_YELLOW}Default target is already graphical.target.${C_RESET}"
        else
            sudo systemctl set-default graphical.target
            echo -e "${C_GREEN}Set default target to graphical.target.${C_RESET}"
        fi
    fi
fi

# ─── Identificacao da maquina (Pretty Hostname opcional) ──────────────────────
print_header "Identificacao da maquina (Pretty Hostname)"
if ! command -v hostnamectl &> /dev/null; then
    echo -e "${C_YELLOW}hostnamectl not available. Skipping pretty hostname.${C_RESET}"
else
    current_pretty="$(hostnamectl --pretty 2> /dev/null || true)"

    if only_missing && [ -n "$current_pretty" ]; then
        keep_existing "the pretty hostname ($current_pretty)"
    elif [ -n "${PRETTY_HOSTNAME:-}" ]; then
        if [ "$current_pretty" = "$PRETTY_HOSTNAME" ]; then
            echo -e "${C_YELLOW}Pretty hostname already set to '$current_pretty'.${C_RESET}"
        else
            sudo hostnamectl set-hostname --pretty "$PRETTY_HOSTNAME"
            echo -e "${C_GREEN}Pretty hostname set to '$PRETTY_HOSTNAME'.${C_RESET}"
        fi
    elif [ -t 0 ] && [ "${DOTFILES_RUN_ALL:-0}" != "1" ]; then
        pretty_prompt="Nome legivel da maquina (pretty hostname)"
        if [ -n "$current_pretty" ]; then
            pretty_prompt+=" [atual: $current_pretty; Enter mantem]: "
        else
            pretty_prompt+=" [Enter para pular]: "
        fi
        read -r -p "  $pretty_prompt" pretty_input || pretty_input=""
        if [ -n "$pretty_input" ] && [ "$pretty_input" != "$current_pretty" ]; then
            sudo hostnamectl set-hostname --pretty "$pretty_input"
            echo -e "${C_GREEN}Pretty hostname set to '$pretty_input'.${C_RESET}"
        else
            echo -e "${C_YELLOW}Pretty hostname mantido.${C_RESET}"
        fi
    else
        echo -e "${C_YELLOW}PRETTY_HOSTNAME not set in .env: keeping current pretty hostname (${current_pretty:-unset}).${C_RESET}"
    fi
fi

if [ "$gdm_preinstalled" -eq 0 ] && installed_package "$GDM_PKG" > /dev/null 2>&1 && [ -z "${XDG_CURRENT_DESKTOP:-}" ]; then
    echo -e "\n${C_YELLOW}${C_BOLD}GNOME e $GDM_SVC foram instalados nesta execucao.${C_RESET}"
    echo -e "${C_YELLOW}Reinicie a maquina (sudo systemctl reboot) para entrar na sessao grafica antes de rodar os modulos 11 e 12.${C_RESET}"
fi

echo -e "${C_GREEN}Minimal + GNOME setup finished.${C_RESET}"
