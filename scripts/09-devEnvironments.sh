#!/bin/bash
# MENU_DESC: Dev tools: Rust, Node, uv, Tauri, AI CLIs
# CATEGORY: DEVELOPMENT
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro

# Load existing paths so installed status checks detect previous runs in non-interactive shells
if [ -f "$HOME/.cargo/env" ]; then
    source "$HOME/.cargo/env"
fi
FNM_PATH="$HOME/.local/share/fnm"
PNPM_HOME="$HOME/.local/share/pnpm"
export PNPM_HOME
export PATH="$HOME/.local/bin:$FNM_PATH:$PATH"

tauri_installed=0
if is_dnf; then
    tauri_installed="$(pkgs_all_installed_flag webkit2gtk4.1-devel openssl-devel libappindicator-gtk3-devel libayatana-appindicator-gtk3-devel librsvg2-devel libxdo-devel)"
else
    tauri_installed="$(pkgs_all_installed_flag libwebkit2gtk-4.1-dev build-essential libxdo-dev libssl-dev libayatana-appindicator3-dev librsvg2-dev)"
fi
fnm_installed=0
if command -v fnm &> /dev/null || [ -x "$FNM_PATH/fnm" ]; then
    fnm_installed=1
fi
pnpm_installed=0
if [ -x "$PNPM_HOME/bin/pnpm" ]; then
    pnpm_installed=1
fi

DEV_OPTIONS=(
    "tauri|Build e Tauri deps|Toolchain C, WebKitGTK, OpenSSL e deps do Tauri|$tauri_installed"
    "rust|Rust & Cargo|Toolchain Rust via rustup|$(cmd_installed_flag cargo)"
    "eza|eza|Listagem moderna de arquivos (alternativa ao ls)|$(cmd_installed_flag eza)"
    "uv|Python (uv)|Gerenciador moderno de pacotes Python|$(cmd_installed_flag uv)"
    "node|Node.js (fnm)|Fast Node Manager + Node.js LTS|$fnm_installed"
    "pnpm|pnpm (standalone)|Gerenciador de pacotes JS autonomo|$pnpm_installed"
    "claude|Claude Code (CLI)|CLI oficial da Anthropic (~/.local/bin)|$(cmd_installed_flag claude)"
    "agy|Antigravity CLI (agy)|CLI oficial do Antigravity (~/.local/bin)|$(cmd_installed_flag agy)"
)
if gnome_only "the GNOME extension development tools"; then
    DEV_OPTIONS+=("gnome-ext|Dev de extensoes GNOME|gettext, zip, dbus-daemon e mutter-devkit|$(pkgs_all_installed_flag gettext zip dbus-daemon)")
fi

select_items "Ambientes e Ferramentas de Desenvolvimento" "${DEV_OPTIONS[@]}"

if [ ${#SELECTED_ITEMS[@]} -eq 0 ]; then
    echo -e "${C_YELLOW}Nenhuma ferramenta de desenvolvimento selecionada.${C_RESET}"
    exit 0
fi

# Packages installed here; installed ones with a newer version are offered at the end in a
# single question. Languages (Rust, Node, pnpm, uv) are asked one by one, since changing
# their version is what most often breaks projects. See the update policy in lib.sh.
OFFER=()

apt_updated=0
ensure_apt_updated() {
    if is_apt && [ "$apt_updated" -eq 0 ]; then
        sudo apt-get update
        apt_updated=1
    fi
}

# ─── Build / Tauri Dependencies ───────────────────────────────────────────────
# First, so that anything compiled below (cargo, native npm modules) finds a C toolchain.
if is_selected tauri; then
    print_header "Installing build and Tauri system dependencies"
    if is_apt; then
        ensure_apt_updated
        PACKAGES=(libwebkit2gtk-4.1-dev build-essential curl wget file libxdo-dev libssl-dev
            libayatana-appindicator3-dev librsvg2-dev)
    elif is_dnf; then
        # Tray icons: libappindicator is the one in Tauri's guide, libayatana the one the tray
        # crate loads first (the apt branch only has the Ayatana one)
        PACKAGES=(webkit2gtk4.1-devel openssl-devel curl wget file libappindicator-gtk3-devel
            libayatana-appindicator-gtk3-devel librsvg2-devel libxdo-devel @c-development)
    fi
    install_missing_packages "${PACKAGES[@]}"
    OFFER+=("${PACKAGES[@]}")
fi

# ─── Rust & Cargo ─────────────────────────────────────────────────────────────
if is_selected rust; then
    print_header "Setting up Rust (rustup)"
    if ! command -v cargo &>/dev/null; then
        echo -e "${C_BLUE}Installing Rust and Cargo...${C_RESET}"
        # --no-modify-path: the repo .zshrc already loads ~/.cargo/env
        if is_dnf; then
            install_missing_packages rustup
            rustup-init -y --no-modify-path
        else
            ensure_command curl curl curl
            curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
        fi
        source "$HOME/.cargo/env"
    elif command -v rustup &>/dev/null; then
        echo -e "${C_YELLOW}Rust is already installed.${C_RESET}"
        # e.g. "stable-x86_64-unknown-linux-gnu - update available: 1.98.1 (...) -> 1.99.0 (...)"
        mapfile -t rust_lines < <(rustup check 2> /dev/null \
            | sed -nE 's/^([^ ]+) - update available: ([^ ]+) .* -> ([^ ]+) .*/\1 \2 -> \3/p')
        if confirm_updates "Rust (toolchain)" "${rust_lines[@]}"; then
            rustup update --no-self-update
        fi
    else
        echo -e "${C_YELLOW}Rust is already installed (not managed by rustup).${C_RESET}"
    fi
    if is_dnf; then
        OFFER+=(rustup)
    fi
fi

# ─── Eza (Modern ls) ──────────────────────────────────────────────────────────
# Native package where the distribution has it (Fedora, Ubuntu 24.04+, Debian 13+)
if is_selected eza; then
    print_header "Setting up eza"
    ensure_apt_updated
    if is_dnf || apt-cache show eza &>/dev/null; then
        install_missing_packages eza
        OFFER+=(eza)
    elif ! command -v eza &>/dev/null; then
        if ! command -v cargo &>/dev/null; then
            echo -e "${C_YELLOW}eza is not in apt and cargo is not installed. Select Rust as well to build eza.${C_RESET}"
        else
            echo -e "${C_BLUE}Installing eza (cargo)...${C_RESET}"
            cargo install --locked eza
        fi
    else
        echo -e "${C_YELLOW}eza is already installed.${C_RESET}"
    fi
fi

# ─── Python (uv) ──────────────────────────────────────────────────────────────
if is_selected uv; then
    print_header "Setting up Python (uv)"
    if is_dnf; then
        install_missing_packages uv
        OFFER+=(uv)
    elif ! command -v uv &>/dev/null; then
        ensure_command curl curl curl
        echo -e "${C_BLUE}Installing uv (Modern Python package manager)...${C_RESET}"
        curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
    elif [ "$(command -v uv)" = "$HOME/.local/bin/uv" ]; then
        ensure_command curl curl curl
        # Installed by the official installer, so it can update itself
        uv_current="$(uv --version | awk '{ print $2 }')"
        # Version checks never abort the module: offline means "could not check"
        uv_latest="$(curl -fsSI https://github.com/astral-sh/uv/releases/latest | sed -n 's#^location: .*/tag/##ip' | tr -d '\r')" || uv_latest=""
        if [ -n "$uv_latest" ] && version_gt "$uv_latest" "$uv_current" \
            && confirm_updates "uv" "uv $uv_current -> $uv_latest"; then
            uv self update
        fi
    else
        echo -e "${C_YELLOW}uv is already installed.${C_RESET}"
    fi
fi

# ─── Node.js (fnm) ────────────────────────────────────────────────────────────
if is_selected node; then
    print_header "Setting up Node.js (fnm)"
    ensure_command curl curl curl
    ensure_command unzip unzip unzip   # required by the fnm installer

    if ! command -v fnm &>/dev/null && [ ! -x "$FNM_PATH/fnm" ]; then
        echo -e "${C_BLUE}Installing fnm (Fast Node Manager)...${C_RESET}"
        curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell --install-dir "$FNM_PATH"
    else
        echo -e "${C_YELLOW}fnm is already installed.${C_RESET}"
    fi

    eval "$(fnm env --shell bash)"

    # Each step is checked on its own, so a rerun completes a previously interrupted setup.
    # e.g. "* v24.21.0 default"
    node_default="$(fnm list | sed -nE 's/^\* (v[0-9.]+) .*default.*/\1/p' | head -n1)"
    if [ -z "$node_default" ]; then
        echo -e "${C_BLUE}Installing Node.js (latest LTS)...${C_RESET}"
        fnm install --lts
        fnm default lts-latest
    else
        echo -e "${C_YELLOW}fnm default Node.js version: $node_default${C_RESET}"
        node_lts="$(fnm list-remote --lts | tail -n1 | awk '{ print $1 }')" || node_lts=""
        if [ -n "$node_lts" ] && version_gt "$node_lts" "$node_default" \
            && confirm_updates "Node.js (versao padrao do fnm; pacotes globais do npm ficam na versao anterior)" \
                "node $node_default -> $node_lts (LTS)"; then
            if ! fnm list | grep -qF "$node_lts"; then
                fnm install "$node_lts"
            fi
            fnm default "$node_lts"
        fi
    fi
    fnm use default
fi

# ─── PNPM ─────────────────────────────────────────────────────────────────────
# pnpm: official standalone build, independent of the Node version selected in fnm.
# Its installer always runs 'pnpm setup', which appends to the shell rc file, so it runs
# with a throwaway HOME: the repo .zshrc already exports PNPM_HOME and its PATH.
if is_selected pnpm; then
    print_header "Setting up pnpm (standalone)"
    ensure_command curl curl curl
    if [ ! -x "$PNPM_HOME/bin/pnpm" ]; then
        echo -e "${C_BLUE}Installing pnpm (standalone)...${C_RESET}"
        throwaway_home="$(mktemp -d)"
        curl -fsSL https://get.pnpm.io/install.sh | env HOME="$throwaway_home" PNPM_HOME="$PNPM_HOME" SHELL=/bin/bash sh -
        rm -rf "$throwaway_home"
    else
        echo -e "${C_YELLOW}pnpm is already installed.${C_RESET}"
        pnpm_current="$("$PNPM_HOME/bin/pnpm" --version)"
        pnpm_latest="$(curl -fsS https://registry.npmjs.org/pnpm/latest | sed -nE 's/.*"version":"([^"]+)".*/\1/p')" || pnpm_latest=""
        if [ -n "$pnpm_latest" ] && version_gt "$pnpm_latest" "$pnpm_current" \
            && confirm_updates "pnpm" "pnpm $pnpm_current -> $pnpm_latest"; then
            "$PNPM_HOME/bin/pnpm" self-update
        fi
    fi
fi

# ─── Claude Code ──────────────────────────────────────────────────────────────
# Official recommended method (native installer): installs into ~/.local/bin and
# updates itself in the background. It refuses to run under sudo by design.
if is_selected claude; then
    print_header "Setting up Claude Code"
    ensure_command curl curl curl
    if ! command -v claude &>/dev/null; then
        echo -e "${C_BLUE}Installing Claude Code (native installer)...${C_RESET}"
        curl -fsSL https://claude.ai/install.sh | bash
    else
        echo -e "${C_YELLOW}Claude Code is already installed (it updates itself in the background).${C_RESET}"
    fi
fi

# ─── Antigravity CLI ──────────────────────────────────────────────────────────
# Official installer: the 'agy' binary goes to ~/.local/bin and updates itself. Its last
# step ('agy install') edits shell profiles, so it runs with a throwaway HOME; the repo
# .zshrc already has ~/.local/bin on the PATH.
if is_selected agy; then
    print_header "Setting up Antigravity CLI"
    ensure_command curl curl curl
    if ! command -v agy &>/dev/null; then
        echo -e "${C_BLUE}Installing Antigravity CLI (official installer)...${C_RESET}"
        mkdir -p "$HOME/.local/bin"
        throwaway_home="$(mktemp -d)"
        curl -fsSL https://antigravity.google/cli/install.sh | env HOME="$throwaway_home" bash -s -- --dir "$HOME/.local/bin"
        rm -rf "$throwaway_home"
    else
        echo -e "${C_YELLOW}Antigravity CLI is already installed (it updates itself in the background).${C_RESET}"
    fi
fi

# ─── GNOME Extension Development ──────────────────────────────────────────────
# What the ./build.sh of your own extensions needs beyond GNOME Shell and gjs: gettext
# (translations), zip (pack), dbus-daemon (dbus-run-session for 'dev' and 'test') and, from
# GNOME 49, mutter-devkit (the nested shell of 'dev'; before 49, --nested is built in).
if is_selected gnome-ext; then
    print_header "Setting up GNOME extension development tools"
    ensure_apt_updated
    EXT_DEV=(gettext zip dbus-daemon)
    shell_major="$(gnome-shell --version | awk '{ split($3, v, "."); print v[1] }')"
    if is_dnf && [ "$shell_major" -ge 49 ]; then
        EXT_DEV+=(mutter-devkit)
    fi
    install_missing_packages "${EXT_DEV[@]}"
    OFFER+=("${EXT_DEV[@]}")
fi

if [ ${#OFFER[@]} -gt 0 ]; then
    offer_package_upgrades "09 - pacotes de desenvolvimento" "${OFFER[@]}"
fi

echo -e "${C_GREEN}Selected dev environments configured!${C_RESET}"
