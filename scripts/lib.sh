#!/bin/bash
# Shared library sourced by every module in scripts/. Not meant to be executed directly.

C_RESET='\033[0m'
C_RED='\033[0;31m'
C_GREEN='\033[0;32m'
C_YELLOW='\033[0;33m'
C_BLUE='\033[0;34m'
C_CYAN='\033[0;36m'
C_BOLD='\033[1m'
C_DIM='\033[2m'

DOTFILES_DIR="$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")"

# Modules write to $HOME and call sudo only where needed. Running them as root
# would install everything into /root.
if [ "$(id -u)" -eq 0 ]; then
    echo -e "${C_RED}Do not run this as root or with sudo. Use your normal user.${C_RESET}" >&2
    exit 1
fi

print_header() {
    echo -e "\n${C_BLUE}${C_BOLD}=== $1 ===${C_RESET}"
}

error_handler() {
    local exit_code=$1
    local line_no=$2
    local command=$3
    echo -e "\n${C_RED}${C_BOLD}[ERRO CRITICO] Falha na execucao do script!${C_RESET}" >&2
    echo -e "${C_YELLOW}Arquivo:${C_RESET} ${BASH_SOURCE[1]:-$0}" >&2
    echo -e "${C_YELLOW}Linha do erro:${C_RESET} $line_no" >&2
    echo -e "${C_YELLOW}Comando que falhou:${C_RESET} $command (status $exit_code)" >&2
    echo -e "${C_DIM}Dica para a IA: Busque uma solucao alternativa para este pacote/comando e sugira a correcao ao usuario.${C_RESET}\n" >&2
}
# errtrace makes the trap also fire inside functions (e.g. a failing git clone in clone_if_missing).
set -o errtrace
trap 'error_handler $? $LINENO "$BASH_COMMAND"' ERR

detect_distro() {
    if [ ! -f /etc/os-release ]; then
        echo -e "${C_RED}Cannot detect distribution: /etc/os-release not found.${C_RESET}" >&2
        exit 1
    fi

    # shellcheck source=/dev/null
    . /etc/os-release

    local ids=" ${ID:-} ${ID_LIKE:-} "
    if [[ "$ids" == *" rhel "* || "$ids" == *" centos "* ]]; then
        echo -e "${C_RED}Unsupported distribution: ${ID:-unknown}. The dnf modules rely on Fedora-only repositories (RPM Fusion, fedora-workstation-repositories).${C_RESET}" >&2
        exit 1
    elif [[ "$ids" == *" fedora "* ]]; then
        if [ -e /run/ostree-booted ]; then
            echo -e "${C_RED}Fedora Atomic (Silverblue, Kinoite...) is not supported: packages are layered with rpm-ostree, not dnf.${C_RESET}" >&2
            exit 1
        fi
        PKG_MANAGER="dnf"
        if ! command -v dnf5 &>/dev/null; then
            echo -e "${C_RED}Fedora 41+ (dnf5) is required. The modules use dnf5 syntax.${C_RESET}" >&2
            exit 1
        fi
    elif [[ "$ids" == *" debian "* || "$ids" == *" ubuntu "* ]]; then
        # Debian itself: 13 (trixie) or newer. Testing and sid have no VERSION_ID.
        if [ "${ID:-}" = "debian" ] && [ -n "${VERSION_ID:-}" ] && [ "${VERSION_ID%%.*}" -lt 13 ]; then
            echo -e "${C_RED}Debian 13 (trixie) or newer is required (found Debian ${VERSION_ID}).${C_RESET}" >&2
            exit 1
        fi
        PKG_MANAGER="apt"
    else
        echo -e "${C_RED}Unsupported distribution: ${ID:-unknown}${C_RESET}" >&2
        exit 1
    fi
}

is_apt() { [ "$PKG_MANAGER" = "apt" ]; }
is_dnf() { [ "$PKG_MANAGER" = "dnf" ]; }
# Debian itself, not Ubuntu or another derivative (after detect_distro)
is_debian() { [ "${ID:-}" = "debian" ]; }

# Group whose members may use sudo: wheel on Fedora, sudo on Debian and Ubuntu
admin_group() {
    if is_dnf; then echo "wheel"; else echo "sudo"; fi
}

# True when this session can already use sudo: the command exists and the session belongs
# to an admin group (a group added later only counts after a new login) or has a cached
# sudo credential. Module 00 sets this up when it is missing.
has_sudo_access() {
    command -v sudo > /dev/null || return 1
    if id -nG | tr ' ' '\n' | grep -qxE 'sudo|wheel|admin'; then
        return 0
    fi
    sudo -n true 2> /dev/null
}

# ─── Desktop ──────────────────────────────────────────────────────────────────
# The project targets GNOME. Everything GNOME-specific (settings, extensions, themes, GNOME
# apps) runs only when GNOME is detected; on other desktops it is skipped, never an error.
# GNOME: GNOME Shell is installed and the graphical session is GNOME (XDG_CURRENT_DESKTOP is
# "GNOME" on Fedora, "ubuntu:GNOME" on Ubuntu). Without a graphical session (TTY, SSH),
# having GNOME Shell installed is enough.
is_gnome() {
    command -v gnome-shell &> /dev/null || return 1
    [ -z "${XDG_CURRENT_DESKTOP:-}" ] || [[ ":${XDG_CURRENT_DESKTOP^^}:" == *:GNOME:* ]]
}

# Guard for a GNOME step inside a module: returns 1, saying what is skipped, elsewhere.
# Usage: if gnome_only "GNOME Tweaks"; then ...; fi
gnome_only() {
    if is_gnome; then
        return 0
    fi
    echo -e "${C_YELLOW}GNOME not detected (desktop: ${XDG_CURRENT_DESKTOP:-unknown}). Skipping $1.${C_RESET}"
    return 1
}

# For modules that only configure GNOME: elsewhere, ends the module successfully
require_gnome() {
    if ! is_gnome; then
        echo -e "${C_YELLOW}GNOME not detected (desktop: ${XDG_CURRENT_DESKTOP:-unknown}). This module only configures GNOME: skipping.${C_RESET}"
        exit 0
    fi
}

ensure_command() {
    local cmd=$1
    local pkg_apt=${2:-$1}
    local pkg_dnf=${3:-$1}
    if ! command -v "$cmd" &>/dev/null; then
        echo -e "${C_YELLOW}Installing missing dependency: $cmd${C_RESET}"
        if is_apt; then
            local apt_opts=()
            if [ "${NO_WEAK_DEPS:-0}" = "1" ]; then
                apt_opts+=(--no-install-recommends)
            fi
            sudo apt-get install -y "${apt_opts[@]}" "$pkg_apt"
        elif is_dnf; then
            local dnf_opts=()
            if [ "${NO_WEAK_DEPS:-0}" = "1" ] || [ "${DNF_NO_WEAK_DEPS:-0}" = "1" ]; then
                dnf_opts+=(--setopt=install_weak_deps=False)
            fi
            sudo dnf install -y "${dnf_opts[@]}" "$pkg_dnf"
        fi
    fi
}

clone_if_missing() {
    local repo=$1
    local dest=$2
    if [ ! -d "$dest" ]; then
        echo "Cloning $(basename "$dest")..."
        git clone "$repo" "$dest"
    else
        echo -e "${C_YELLOW}Already installed/exists: $(basename "$dest")${C_RESET}"
    fi
}

# Loads optional settings from the git-ignored .env (see .env.example for the keys).
load_env() {
    if [ -f "$DOTFILES_DIR/.env" ]; then
        # shellcheck source=/dev/null
        source "$DOTFILES_DIR/.env"
    fi
}

# Flathub as a system remote. Fedora may ship it disabled or filtered.
ensure_flathub() {
    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    sudo flatpak remote-modify --enable --no-filter flathub
}

# GDM's own dconf database (the login screen). Fedora reads keyfiles from /etc/dconf/db/gdm.d
# (system-db:gdm, compiled by 'dconf update'); Debian and Ubuntu compile the greeter defaults
# from /usr/share/gdm/dconf with the gdm3 package's generate-config. Prints the keyfile folder,
# or nothing without GDM; returns 1 for an unknown layout.
gdm_dconf_dir() {
    local profile
    for profile in /etc/dconf/profile/gdm /usr/share/dconf/profile/gdm; do
        [ -f "$profile" ] || continue
        if grep -qx 'system-db:gdm' "$profile"; then
            echo /etc/dconf/db/gdm.d
        elif [ -x /usr/share/gdm/generate-config ]; then
            echo /usr/share/gdm/dconf
        else
            return 1
        fi
        return 0
    done
}

# Compiles GDM's database after a keyfile in the folder $1 (from gdm_dconf_dir) changed
gdm_dconf_update() {
    if [ "$1" = /etc/dconf/db/gdm.d ]; then
        sudo dconf update
    else
        sudo /usr/share/gdm/generate-config
    fi
}

# Python with GdkPixbuf, what GNOME uses to draw wallpapers and user pictures: an image it
# opens is an image GNOME can show
ensure_gdkpixbuf() {
    ensure_command python3 python3 python3
    if ! python3 -c 'import gi; gi.require_version("GdkPixbuf", "2.0"); from gi.repository import GdkPixbuf' 2> /dev/null; then
        if is_dnf; then
            install_missing_packages python3-gobject gdk-pixbuf2
        else
            install_missing_packages python3-gi gir1.2-gdkpixbuf-2.0
        fi
    fi
}

# ─── Config mode ──────────────────────────────────────────────────────────────
# What happens to what the system already has:
#   full    - apply the repository configuration (the original behavior)
#   missing - complete a system that is already partly set up: install what is missing,
#             remove nothing, and set only what is still unset (files that do not exist,
#             git and dconf keys still at their default). Settings that always have a
#             value (default shell, GRUB, boot splash, wallpaper, services) are kept,
#             unless their software was installed by the same run.
# app.sh passes it in DOTFILES_CONFIG_MODE (--full/--only-missing or CONFIG_MODE in .env).
resolve_config_mode() {
    local mode="${DOTFILES_CONFIG_MODE:-}"
    if [ -z "$mode" ] && [ -f "$DOTFILES_DIR/.env" ]; then
        mode="$(bash -c 'source "$1" > /dev/null 2>&1; printf "%s" "${CONFIG_MODE:-}"' _ "$DOTFILES_DIR/.env")"
    fi
    case "${mode:-full}" in
        full|missing) CONFIG_MODE="${mode:-full}" ;;
        *)
            echo -e "${C_RED}Invalid config mode '$mode' (use full or missing).${C_RESET}" >&2
            exit 1
            ;;
    esac
}
resolve_config_mode

only_missing() { [ "$CONFIG_MODE" = "missing" ]; }

# Says that an existing setting was left as it is (only-missing mode)
keep_existing() {
    echo -e "${C_YELLOW}Only-missing mode: keeping $1.${C_RESET}"
}

# ─── Experimental (beta) modules ──────────────────────────────────────────────
# A module with "# STAGE: beta" changes something riskier than the rest. app.sh lists and runs
# it only with --beta, and the module asks for confirmation before changing anything. Its
# header holds the warning, one or more lines of each:
#   # BETA_FUNCTION: what it is for     # BETA_DOES: what it changes, technically
#   # BETA_RISK: what can go wrong      # BETA_UNDO: how to go back

# Prints the warning of the beta module $1 (a script path)
beta_notice() {
    local file=$1 tag label
    echo -e "\n${C_RED}${C_BOLD}!! MODULO EXPERIMENTAL (beta): $(basename "$file")${C_RESET}"
    for tag in FUNCTION DOES RISK UNDO; do
        case "$tag" in
            FUNCTION) label="Funcao" ;;
            DOES)     label="O que faz" ;;
            RISK)     label="Riscos" ;;
            UNDO)     label="Como desfazer" ;;
        esac
        echo -e "${C_BOLD}  $label:${C_RESET}"
        sed -n "s/^# BETA_$tag:[[:space:]]*/    - /p" "$file"
    done
}

# Called by every beta module before it changes anything. app.sh --all --beta confirms all of
# them at the start (DOTFILES_BETA_CONFIRMED=1); otherwise the module shows its warning and asks.
# Anything but "sim" (or no terminal to ask on) ends the module without changes.
confirm_beta() {
    local answer=""
    if [ "${DOTFILES_BETA_CONFIRMED:-}" = "1" ]; then
        echo -e "${C_YELLOW}Modulo experimental confirmado no inicio da execucao.${C_RESET}"
        return 0
    fi
    beta_notice "$0"
    if [ ! -t 0 ]; then
        echo -e "${C_YELLOW}Sem terminal para confirmar: nada foi alterado.${C_RESET}"
        exit 0
    fi
    read -r -p "  Digite 'sim' para executar: " answer || true
    if [ "$answer" != "sim" ]; then
        echo -e "${C_YELLOW}Nao confirmado: nada foi alterado.${C_RESET}"
        exit 0
    fi
}

# ─── Choices in a menu ────────────────────────────────────────────────────────
# Modules with several options (15, 16) take each choice from a command line option, then
# .env, then a menu, then the installed value (see 03-standards.md, section 5).

# True when a menu may be shown: on a terminal, and not in a run that ./app.sh --all --beta
# confirmed at its start to go on unattended
can_choose() {
    [ -t 0 ] && [ "${DOTFILES_BETA_CONFIRMED:-}" != "1" ]
}

# Numbered menu of "name|description" entries. $1: title, $2: current name, then the entries.
# Takes a number or a name; Enter keeps the current one. Sets CHOICE.
choose_option() {
    local title=$1 current=$2 entry name mark answer i=1
    shift 2
    echo -e "\n${C_BOLD}$title${C_RESET}"
    for entry in "$@"; do
        name="${entry%%|*}"
        mark=""
        if [ "$name" = "$current" ]; then
            mark="  (atual)"
        fi
        printf '  %d) %-12s %s%s\n' "$i" "$name" "${entry#*|}" "$mark"
        i=$((i + 1))
    done
    while true; do
        # Ctrl+D counts as Enter (keep the current one)
        read -r -p "  Numero ou nome [Enter mantem $current]: " answer || answer=""
        if [ -z "$answer" ]; then
            CHOICE="$current"
            return
        fi
        if [[ "$answer" =~ ^[0-9]+$ ]] && [ "$answer" -ge 1 ] && [ "$answer" -le $# ]; then
            entry="${!answer}"
            CHOICE="${entry%%|*}"
            return
        fi
        for entry in "$@"; do
            if [ "${entry%%|*}" = "$answer" ]; then
                CHOICE="$answer"
                return
            fi
        done
        echo -e "${C_YELLOW}  Opcao invalida.${C_RESET}"
    done
}

# A whole number from 0 to $3. $1: question, $2: current value. Enter keeps it. Sets CHOICE.
choose_number() {
    local answer
    while true; do
        # Ctrl+D counts as Enter (keep the current one)
        read -r -p "  $1 (0 a $3) [Enter mantem $2]: " answer || answer=""
        if [ -z "$answer" ]; then
            CHOICE="$2"
            return
        fi
        if [[ "$answer" =~ ^[0-9]+$ ]] && [ "$answer" -le "$3" ]; then
            CHOICE="$answer"
            return
        fi
        echo -e "${C_YELLOW}  Use um numero de 0 a $3.${C_RESET}"
    done
}

# ─── Interactive multi-select per section ─────────────────────────────────────
# Lets the user pick which items to install in a section, or install defaults/all.
# Usage: select_items "Section title" "id|Label|Description[|installed[|default_in_all]]" ...
# Sets SELECTED_ITEMS=() with the chosen ids.
# - Interactive: numbers/ranges ("1 3 5-8"), 'd'/Enter = defaults (or all when none are
#   optional), 'a' = all items in section, 'n'/Ctrl+D = skip.
# - DOTFILES_SELECT_ALL=1: selects every item without prompting.
# - DOTFILES_RUN_ALL=1 or no terminal: selects every item with default_in_all=1 (default: 1),
#   avoiding installing optional extras in unattended --all runs.
select_items() {
    local title=$1
    shift
    SELECTED_ITEMS=()
    if [ $# -eq 0 ]; then
        return 0
    fi

    local ids=() labels=() descs=() installed_flags=() auto_flags=() default_ids=()
    local entry id label desc inst auto has_optional=0
    for entry in "$@"; do
        IFS='|' read -r id label desc inst auto <<< "$entry"
        ids+=("$id")
        labels+=("${label:-$id}")
        descs+=("${desc:-}")
        installed_flags+=("${inst:-0}")
        auto="${auto:-1}"
        auto_flags+=("$auto")
        if [ "$auto" = "1" ]; then
            default_ids+=("$id")
        else
            has_optional=1
        fi
    done

    if [ "${DOTFILES_SELECT_ALL:-0}" = "1" ]; then
        SELECTED_ITEMS=("${ids[@]}")
        echo -e "${C_DIM}  $title: selecionando todos os ${#ids[@]} item(ns).${C_RESET}"
        return 0
    fi

    if [ ! -t 0 ] || [ "${DOTFILES_RUN_ALL:-0}" = "1" ]; then
        SELECTED_ITEMS=("${default_ids[@]}")
        echo -e "${C_DIM}  $title: selecionando ${#SELECTED_ITEMS[@]} de ${#ids[@]} item(ns) padrao (modo automatico).${C_RESET}"
        return 0
    fi

    echo -e "\n${C_CYAN}${C_BOLD}$title${C_RESET}"
    local i status_tag
    for i in "${!ids[@]}"; do
        status_tag=""
        if [ "${auto_flags[$i]}" = "0" ]; then
            status_tag+=" ${C_YELLOW}[opcional]${C_RESET}"
        fi
        if [ "${installed_flags[$i]}" = "1" ]; then
            status_tag+=" ${C_GREEN}[instalado]${C_RESET}"
        fi
        if [ -n "${descs[$i]}" ]; then
            printf "  ${C_CYAN}[%2d]${C_RESET} %-24s ${C_DIM}%s${C_RESET}%b\n" \
                "$((i + 1))" "${labels[$i]}" "${descs[$i]}" "$status_tag"
        else
            printf "  ${C_CYAN}[%2d]${C_RESET} %s%b\n" "$((i + 1))" "${labels[$i]}" "$status_tag"
        fi
    done
    if [ "$has_optional" -eq 1 ]; then
        printf "  ${C_GREEN}[ d]${C_RESET} ${C_BOLD}Instalar PADROES desta secao (%d de %d)${C_RESET}\n" \
            "${#default_ids[@]}" "${#ids[@]}"
        printf "  ${C_GREEN}[ a]${C_RESET} Instalar TODOS desta secao (inclui opcionais)\n"
    else
        printf "  ${C_GREEN}[ a]${C_RESET} ${C_BOLD}Instalar TODOS desta secao${C_RESET}\n"
    fi
    printf "  ${C_YELLOW}[ n]${C_RESET} Nenhum (pular esta secao)\n"

    local prompt="  Escolha (ex: 1 3 5-8), 'a' todos, 'n' nenhum [Enter = todos]: "
    if [ "$has_optional" -eq 1 ]; then
        prompt="  Escolha (ex: 1 3 5-8), 'd' padroes, 'a' todos, 'n' nenhum [Enter = padroes]: "
    fi

    local answer lower normalized token start end num valid
    local tokens=() picked=() seen=()
    while true; do
        # Ctrl+D (EOF) skips safely instead of installing everything unexpectedly
        if ! read -r -p "$prompt" answer; then
            echo ""
            answer="n"
        fi
        answer="${answer#"${answer%%[![:space:]]*}"}"
        answer="${answer%"${answer##*[![:space:]]}"}"
        lower="${answer,,}"

        if [ -z "$lower" ]; then
            if [ "$has_optional" -eq 1 ]; then
                SELECTED_ITEMS=("${default_ids[@]}")
                echo -e "${C_DIM}  Selecionados: padroes (${#SELECTED_ITEMS[@]} de ${#ids[@]}).${C_RESET}"
            else
                SELECTED_ITEMS=("${ids[@]}")
                echo -e "${C_DIM}  Selecionados: todos (${#SELECTED_ITEMS[@]}).${C_RESET}"
            fi
            return 0
        fi
        if [ "$lower" = "d" ] || [ "$lower" = "default" ] || [ "$lower" = "padrao" ] || [ "$lower" = "padroes" ]; then
            SELECTED_ITEMS=("${default_ids[@]}")
            echo -e "${C_DIM}  Selecionados: padroes (${#SELECTED_ITEMS[@]} de ${#ids[@]}).${C_RESET}"
            return 0
        fi
        if [ "$lower" = "a" ] || [ "$lower" = "all" ] \
            || [ "$lower" = "t" ] || [ "$lower" = "todos" ] || [ "$lower" = "tudo" ]; then
            SELECTED_ITEMS=("${ids[@]}")
            echo -e "${C_DIM}  Selecionados: todos (${#SELECTED_ITEMS[@]}).${C_RESET}"
            return 0
        fi
        if [ "$lower" = "n" ] || [ "$lower" = "none" ] || [ "$lower" = "nenhum" ] || [ "$lower" = "0" ]; then
            SELECTED_ITEMS=()
            echo -e "${C_YELLOW}  Secao pulada (nenhum item selecionado).${C_RESET}"
            return 0
        fi

        normalized="${answer//,/ }"
        read -r -a tokens <<< "$normalized"
        valid=1
        seen=()
        for token in "${tokens[@]}"; do
            if [[ "$token" =~ ^[0-9]+-[0-9]+$ ]]; then
                start=$((10#${token%-*}))
                end=$((10#${token#*-}))
                if [ "$start" -lt 1 ] || [ "$end" -lt "$start" ] || [ "$end" -gt "${#ids[@]}" ]; then
                    valid=0
                    break
                fi
                for ((num = start; num <= end; num++)); do
                    seen[num]=1
                done
            elif [[ "$token" =~ ^[0-9]+$ ]]; then
                num=$((10#$token))
                if [ "$num" -lt 1 ] || [ "$num" -gt "${#ids[@]}" ]; then
                    valid=0
                    break
                fi
                seen[num]=1
            else
                valid=0
                break
            fi
        done

        if [ "$valid" -eq 1 ]; then
            picked=()
            for ((num = 1; num <= ${#ids[@]}; num++)); do
                if [ -n "${seen[num]:-}" ]; then
                    picked+=("${ids[$((num - 1))]}")
                fi
            done
            SELECTED_ITEMS=("${picked[@]}")
            echo -e "${C_DIM}  Selecionados: ${#SELECTED_ITEMS[@]} de ${#ids[@]} item(ns).${C_RESET}"
            return 0
        fi
        echo -e "${C_YELLOW}  Entrada invalida. Use numeros de 1 a ${#ids[@]} (ex: 1 3 5-7), 'd', 'a' ou 'n'.${C_RESET}"
    done
}

# True when $1 is present in SELECTED_ITEMS (populated by select_items)
is_selected() {
    local target=$1 item
    for item in "${SELECTED_ITEMS[@]}"; do
        [ "$item" = "$target" ] && return 0
    done
    return 1
}

# Status helpers for select_items: print 1 when already installed, 0 otherwise
pkg_installed_flag() {
    if installed_package "$1" > /dev/null 2>&1; then echo 1; else echo 0; fi
}

# Prints 1 only when EVERY given package is installed (ignores @group specs)
pkgs_all_installed_flag() {
    local pkg
    for pkg in "$@"; do
        [[ "$pkg" == @* ]] && continue
        if ! installed_package "$pkg" > /dev/null 2>&1; then
            echo 0
            return 0
        fi
    done
    echo 1
}

cmd_installed_flag() {
    if command -v "$1" &> /dev/null; then echo 1; else echo 0; fi
}

flatpak_installed_flag() {
    if command -v flatpak &> /dev/null && flatpak info --system "$1" &> /dev/null; then
        echo 1
    else
        echo 0
    fi
}

# Optional global or per-module setting (NO_WEAK_DEPS=1; DNF_NO_WEAK_DEPS=1 is also accepted):
# passes --setopt=install_weak_deps=False on dnf and --no-install-recommends on apt.
resolve_no_weak_deps() {
    local val="${NO_WEAK_DEPS:-${DNF_NO_WEAK_DEPS:-}}"
    if [ -z "$val" ] && [ -f "$DOTFILES_DIR/.env" ]; then
        val="$(bash -c 'source "$1" > /dev/null 2>&1; printf "%s" "${NO_WEAK_DEPS:-${DNF_NO_WEAK_DEPS:-}}"' _ "$DOTFILES_DIR/.env")"
    fi
    case "${val:-0}" in
        0|false|no) NO_WEAK_DEPS=0 ;;
        1|true|yes) NO_WEAK_DEPS=1 ;;
        *)
            echo -e "${C_RED}Invalid NO_WEAK_DEPS '$val' (use 0 or 1).${C_RESET}" >&2
            exit 1
            ;;
    esac
    DNF_NO_WEAK_DEPS="$NO_WEAK_DEPS"
}
resolve_no_weak_deps

# ─── Update policy ────────────────────────────────────────────────────────────
# What happens when something is already installed and a newer version exists:
#   ask    - list "current -> new", warn and ask once per group (default answer: keep)
#   update - update without asking (the warning is still shown)
#   keep   - never touch what is installed; only what is missing gets installed
# app.sh passes it in DOTFILES_UPDATE_POLICY (--ask/--update/--keep or UPDATE_POLICY
# in .env). A module run on its own reads .env, and asks only when on a terminal.
# The only-missing mode defaults to keep: updating is not completing.
UPDATE_WARNING="Atencao: versoes novas podem mudar comportamento ou quebrar recursos (configuracoes, plugins, compatibilidade de projetos)."
VERSIONS_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/versions"

resolve_update_policy() {
    local policy="${DOTFILES_UPDATE_POLICY:-}"
    if [ -z "$policy" ] && [ -f "$DOTFILES_DIR/.env" ]; then
        policy="$(bash -c 'source "$1" > /dev/null 2>&1; printf "%s" "${UPDATE_POLICY:-}"' _ "$DOTFILES_DIR/.env")"
    fi
    if [ -z "$policy" ]; then
        if only_missing || [ ! -t 0 ]; then policy="keep"; else policy="ask"; fi
    fi
    case "$policy" in
        ask|update|keep) ;;
        *)
            echo -e "${C_RED}Invalid update policy '$policy' (use ask, update or keep).${C_RESET}" >&2
            exit 1
            ;;
    esac
    if [ "$policy" = "ask" ] && [ ! -t 0 ]; then
        echo -e "${C_YELLOW}No terminal to ask on: keeping installed versions (policy keep).${C_RESET}"
        policy="keep"
    fi
    UPDATE_POLICY="$policy"
}
resolve_update_policy

# $1: group title; remaining arguments: "name current -> new" lines.
# Returns 0 to update the group, 1 to keep the installed versions.
confirm_updates() {
    local title=$1 answer=""
    shift
    if [ $# -eq 0 ]; then
        return 1
    fi
    echo -e "\n${C_CYAN}${C_BOLD}${title}: $# item(s) com versao mais nova${C_RESET}"
    printf '    %s\n' "$@"
    if [ "$UPDATE_POLICY" = "keep" ]; then
        echo -e "${C_YELLOW}  Politica keep: mantendo as versoes instaladas.${C_RESET}"
        return 1
    fi
    echo -e "${C_YELLOW}  ${UPDATE_WARNING}${C_RESET}"
    if [ "$UPDATE_POLICY" = "update" ]; then
        echo "  Politica update: atualizando."
        return 0
    fi
    read -r -p "  Atualizar? [s/N] " answer || true
    [[ "$answer" =~ ^[sSyY]$ ]]
}

# Name of the installed package that provides $1 (handles virtual names such as wget)
installed_package() {
    local out
    if is_dnf; then
        out="$(rpm -q --whatprovides --qf '%{NAME}\n' "$1" 2> /dev/null)" || return 1
    else
        out="$(dpkg-query -W -f='${db:Status-Status} ${Package}\n' "$1" 2> /dev/null)" || return 1
        [[ "$out" == installed\ * ]] || return 1
        out="${out#installed }"
    fi
    printf '%s\n' "${out%%$'\n'*}"
}

# "name current -> new" for every installed package among the arguments with a newer version
package_upgrades() {
    local pkg name names=() current
    for pkg in "$@"; do
        [[ "$pkg" == @* ]] && continue
        if name="$(installed_package "$pkg")"; then
            names+=("$name")
        fi
    done
    if [ ${#names[@]} -eq 0 ]; then
        return 0
    fi
    if is_dnf; then
        dnf repoquery --upgrades --latest-limit=1 --qf '%{name} %{evr}\n' "${names[@]}" 2> /dev/null | sort -u \
            | while read -r name new; do
                current="$(rpm -q --qf '%{EVR}\n' "$name" | head -n1)"
                echo "$name $current -> $new"
            done
    else
        # Lines look like: name/suite 2.0-1 amd64 [upgradable from: 1.0-1]
        apt list --upgradable 2> /dev/null | awk -v list="${names[*]}" '
            BEGIN { n = split(list, a, " "); for (i = 1; i <= n; i++) want[a[i]] = 1 }
            { split($1, p, "/") }
            p[1] in want { old = $NF; sub(/\]$/, "", old); print p[1], old, "->", $2 }'
    fi
}

# Installs the packages that are missing; installed ones are never upgraded here
install_missing_packages() {
    local pkg missing=()
    for pkg in "$@"; do
        if [[ "$pkg" == @* ]] || ! installed_package "$pkg" > /dev/null; then
            missing+=("$pkg")
        fi
    done
    if [ ${#missing[@]} -eq 0 ]; then
        echo -e "${C_YELLOW}All requested packages are already installed.${C_RESET}"
        return 0
    fi
    if is_dnf; then
        local dnf_opts=()
        if [ "${NO_WEAK_DEPS:-0}" = "1" ] || [ "${DNF_NO_WEAK_DEPS:-0}" = "1" ]; then
            dnf_opts+=(--setopt=install_weak_deps=False)
        fi
        sudo dnf install -y "${dnf_opts[@]}" "${missing[@]}"
    else
        local apt_opts=()
        if [ "${NO_WEAK_DEPS:-0}" = "1" ]; then
            apt_opts+=(--no-install-recommends)
        fi
        sudo apt-get install -y "${apt_opts[@]}" "${missing[@]}"
    fi
}

# Offers newer versions of the installed packages among the arguments ($1 is the group title)
offer_package_upgrades() {
    local title=$1 lines=() names=() line
    shift
    mapfile -t lines < <(package_upgrades "$@")
    if confirm_updates "$title" "${lines[@]}"; then
        for line in "${lines[@]}"; do
            names+=("${line%% *}")
        done
        if is_dnf; then
            sudo dnf upgrade -y "${names[@]}"
        else
            sudo apt-get install -y --only-upgrade "${names[@]}"
        fi
    fi
}

# Missing packages are installed; installed ones with a newer version follow the policy
install_packages() {
    local title=$1
    shift
    install_missing_packages "$@"
    offer_package_upgrades "$title" "$@"
}

# Flatpak apps (system scope): installs the missing ones; updates follow the policy
install_flatpaks() {
    local app missing=() installed=() lines=() names=() updates current new line
    for app in "$@"; do
        if flatpak info --system "$app" &> /dev/null; then
            installed+=("$app")
        else
            missing+=("$app")
        fi
    done
    if [ ${#missing[@]} -gt 0 ]; then
        sudo flatpak install -y flathub "${missing[@]}"
    fi
    if [ ${#installed[@]} -eq 0 ]; then
        return 0
    fi
    # Offline: no update information, so installed apps are just kept
    updates="$(flatpak remote-ls --system --updates --app --columns=application,version 2> /dev/null)" || updates=""
    for app in "${installed[@]}"; do
        line="$(awk -F'\t' -v a="$app" '$1 == a' <<< "$updates")"
        if [ -z "$line" ]; then
            continue
        fi
        new="$(cut -f2 <<< "$line")"
        current="$(flatpak list --system --app --columns=application,version | awk -F'\t' -v a="$app" '$1 == a { print $2 }')"
        if [ "$new" = "$current" ]; then
            new="$new (nova revisao)"
        fi
        lines+=("$app ${current:-?} -> ${new:-?}")
    done
    if confirm_updates "Flatpak" "${lines[@]}"; then
        for line in "${lines[@]}"; do
            names+=("${line%% *}")
        done
        sudo flatpak update -y "${names[@]}"
    fi
}

# Git clones (plugins, themes, personal forks): offers a fast-forward when the upstream
# has new commits. Clones with local changes or a diverged history are reported and left
# alone, so local work is never overwritten.
offer_git_updates() {
    local title=$1 dir name behind lines=() dirs=()
    shift
    for dir in "$@"; do
        [ -d "$dir/.git" ] || continue
        name="$(basename "$dir")"
        if ! git -C "$dir" fetch --quiet 2> /dev/null; then
            echo -e "${C_YELLOW}Could not check $name for updates (fetch failed).${C_RESET}"
            continue
        fi
        behind="$(git -C "$dir" rev-list --count 'HEAD..@{upstream}' 2> /dev/null)" || continue
        if [ "$behind" -eq 0 ]; then
            continue
        elif [ -n "$(git -C "$dir" status --porcelain)" ]; then
            echo -e "${C_YELLOW}$name: $behind new upstream commit(s), but it has local changes. Not updated.${C_RESET}"
        elif ! git -C "$dir" merge-base --is-ancestor HEAD '@{upstream}'; then
            echo -e "${C_YELLOW}$name: history diverged from upstream (local commits). Not updated.${C_RESET}"
        else
            lines+=("$name $(git -C "$dir" rev-parse --short HEAD) -> $(git -C "$dir" rev-parse --short '@{upstream}') ($behind commit(s))")
            dirs+=("$dir")
        fi
    done
    if confirm_updates "$title" "${lines[@]}"; then
        for dir in "${dirs[@]}"; do
            git -C "$dir" merge --ff-only --quiet '@{upstream}'
        done
    fi
}

# True when version $1 is newer than $2 (leading "v" ignored)
version_gt() {
    local a="${1#v}" b="${2#v}"
    [ "$a" != "$b" ] && [ "$(printf '%s\n' "$a" "$b" | sort -V | tail -n1)" = "$a" ]
}

# Versions of things installed without a package manager (themes, fonts)
record_version() {
    mkdir -p "$VERSIONS_DIR"
    printf '%s\n' "$2" > "$VERSIONS_DIR/$1"
}

recorded_version() {
    if [ -f "$VERSIONS_DIR/$1" ]; then
        cat "$VERSIONS_DIR/$1"
    else
        echo "desconhecida"
    fi
}

# Latest commit of a remote git repository (12 characters, as recorded), or nothing when
# unreachable. Callers handle the empty result ("could not check"), hence the || true.
remote_git_head() {
    git ls-remote "$1" HEAD 2> /dev/null | cut -c1-12 || true
}

# Installs and updates GTK/icon/cursor themes from git repositories (used by modules 10 and 17).
# Usage: install_git_themes "Update group title" "$temp_dir" "name|repo|folder|theme|icon" ...
install_git_themes() {
    local title=$1 work_dir=$2
    shift 2
    if [ $# -eq 0 ]; then
        return 0
    fi

    ensure_command git git git
    mkdir -p "$HOME/.themes" "$HOME/.local/share/icons"

    local theme_dirs=("$HOME/.themes" "$HOME/.local/share/themes" "${XDG_DATA_HOME:-$HOME/.local/share}/themes")
    local icon_dirs=("$HOME/.local/share/icons" "$HOME/.icons")
    local entry name repo folder kind dir found latest current
    local dirs=() theme_lines=() theme_updates=()

    _install_one_git_theme() {
        local t_name=$1 t_repo=$2
        echo "Downloading $t_name..."
        rm -rf "${work_dir:?}/$t_name"
        git clone --depth=1 "$t_repo" "$work_dir/$t_name"
        (
            cd "$work_dir/$t_name" || exit
            ./install.sh
        )
        record_version "$t_name" "$(git -C "$work_dir/$t_name" rev-parse --short=12 HEAD)"
    }

    for entry in "$@"; do
        IFS='|' read -r name repo folder kind <<< "$entry"
        if [ "$kind" = "theme" ]; then
            dirs=("${theme_dirs[@]}")
        else
            dirs=("${icon_dirs[@]}")
        fi
        found=0
        for dir in "${dirs[@]}"; do
            if [ -e "$dir/$folder" ]; then
                found=1
                break
            fi
        done
        if [ "$found" -eq 0 ]; then
            _install_one_git_theme "$name" "$repo"
            continue
        fi
        latest="$(remote_git_head "$repo")"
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

    if confirm_updates "$title" "${theme_lines[@]}"; then
        for entry in "${theme_updates[@]}"; do
            IFS='|' read -r name repo _ _ <<< "$entry"
            _install_one_git_theme "$name" "$repo"
        done
    fi
}
