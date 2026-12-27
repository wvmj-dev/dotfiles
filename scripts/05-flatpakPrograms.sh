#!/bin/bash
# MENU_DESC: Install Flatpak packages
# CATEGORY: PROGRAMS
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro

print_header "Installing Flatpak programs"

ensure_command flatpak
ensure_flathub

FLATPAK_OPTIONS=(
    "md.obsidian.Obsidian|Obsidian|Base de conhecimento em Markdown|$(flatpak_installed_flag md.obsidian.Obsidian)"
    "com.getpostman.Postman|Postman|Cliente de APIs HTTP|$(flatpak_installed_flag com.getpostman.Postman)"
    "rest.insomnia.Insomnia|Insomnia|Cliente de APIs REST e GraphQL|$(flatpak_installed_flag rest.insomnia.Insomnia)"
    "org.onlyoffice.desktopeditors|OnlyOffice|Suite de escritorio (Docs, Sheets, Slides)|$(flatpak_installed_flag org.onlyoffice.desktopeditors)"
    "com.discordapp.Discord|Discord|Comunicacao por voz e texto|$(flatpak_installed_flag com.discordapp.Discord)"
    "io.dbeaver.DBeaverCommunity|DBeaver Community|Cliente universal de bancos SQL|$(flatpak_installed_flag io.dbeaver.DBeaverCommunity)"
    "com.mongodb.Compass|MongoDB Compass|Interface grafica para MongoDB|$(flatpak_installed_flag com.mongodb.Compass)"
    "org.localsend.localsend_app|LocalSend|Envio de arquivos na rede local|$(flatpak_installed_flag org.localsend.localsend_app)"
    "org.prismlauncher.PrismLauncher|Prism Launcher|Launcher de Minecraft|$(flatpak_installed_flag org.prismlauncher.PrismLauncher)"
    "org.zotero.Zotero|Zotero|Gerenciador de referencias bibliograficas|$(flatpak_installed_flag org.zotero.Zotero)"
    "io.podman_desktop.PodmanDesktop|Podman Desktop|Interface grafica para Podman/containers|$(flatpak_installed_flag io.podman_desktop.PodmanDesktop)"
    "org.inkscape.Inkscape|Inkscape|Editor de graficos vetoriais SVG|$(flatpak_installed_flag org.inkscape.Inkscape)"
    "com.icons8.Lunacy|Lunacy|Editor de design UI/UX|$(flatpak_installed_flag com.icons8.Lunacy)"
    "com.github.tchx84.Flatseal|Flatseal|Gerenciador de permissoes Flatpak|$(flatpak_installed_flag com.github.tchx84.Flatseal)"
    "io.github.flattool.Ignition|Ignition|Gerenciador de apps na inicializacao|$(flatpak_installed_flag io.github.flattool.Ignition)"
)
if gnome_only "Extension Manager"; then
    FLATPAK_OPTIONS+=("com.mattjakeman.ExtensionManager|Extension Manager|Gerenciador de extensoes do GNOME|$(flatpak_installed_flag com.mattjakeman.ExtensionManager)")
fi

select_items "Aplicativos Flatpak (Flathub)" "${FLATPAK_OPTIONS[@]}"

if [ ${#SELECTED_ITEMS[@]} -eq 0 ]; then
    echo -e "${C_YELLOW}Nenhum aplicativo Flatpak selecionado.${C_RESET}"
    exit 0
fi

# System-wide, same scope as the Flathub remote. Missing apps are installed; installed
# ones with an update follow the update policy (see lib.sh).
echo -e "${C_BLUE}Instalando aplicativos selecionados via Flatpak...${C_RESET}"
install_flatpaks "${SELECTED_ITEMS[@]}"

echo -e "${C_GREEN}Flatpak programs installed.${C_RESET}"
