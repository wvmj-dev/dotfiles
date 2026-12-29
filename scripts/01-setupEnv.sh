#!/bin/bash
# MENU_DESC: Set up Dev folders and personal repos
# CATEGORY: ENVIRONMENT
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro
load_env

print_header "Setting up Dev folder structure"

# ─── Directory structure ──────────────────────────────────────────────────────
mkdir -p "$HOME/dev/linux_projects/gnome/extensions"
mkdir -p "$HOME/dev/linux_projects/gnome/grub2"
mkdir -p "$HOME/dev/linux_projects/gnome/plymouth"
mkdir -p "$HOME/dev/personal_projects"
mkdir -p "$HOME/dev/college_projects"

echo -e "${C_GREEN}Folders created.${C_RESET}"

# ─── Personal forks (GNOME extensions and GRUB theme) ────────────────────────
print_header "Cloning personal repositories"

# repository name -> clone directory
# Personal GNOME extensions come from style/gnome/extensions.txt (git:<repo>), keeping a
# single source of truth shared with 11-gnomeSettings.sh.
declare -A forks=(["grub2-theme"]="$HOME/dev/linux_projects/gnome/grub2/grub2-theme")
if gnome_only "your own GNOME extension repositories"; then
    EXTENSIONS_FILE="$DOTFILES_DIR/style/gnome/extensions.txt"
    if [ -f "$EXTENSIONS_FILE" ]; then
        while read -r first second third _; do
            case "$first" in ''|'#'*) continue ;; esac
            source_spec="$second"
            if [ "$first" = "disabled" ]; then
                source_spec="$third"
            fi
            if [[ "$source_spec" == git:* ]]; then
                repo="${source_spec#git:}"
                if [[ "$repo" =~ ^[A-Za-z0-9._-]+$ ]]; then
                    forks["$repo"]="$HOME/dev/linux_projects/gnome/extensions/$repo"
                fi
            fi
        done < "$EXTENSIONS_FILE"
    fi
fi

missing=()
for repo in "${!forks[@]}"; do
    [ -d "${forks[$repo]}" ] || missing+=("$repo")
done

if [ ${#missing[@]} -eq 0 ]; then
    echo -e "${C_YELLOW}Personal repositories already cloned.${C_RESET}"
else
    # The GitHub user comes from .env (GITHUB_USER) or a prompt, never from the code. It is
    # only needed to clone, so nothing is asked when every fork is already there.
    github_user="${GITHUB_USER:-}"
    if [ -z "$github_user" ] && [ -t 0 ]; then
        read -r -p "Type your GitHub username (empty to skip): " github_user || true
    fi

    # GitHub usernames: letters, digits and single hyphens, up to 39 characters. Anything else
    # is a typo or garbage and must not become part of a clone URL (the GRUB theme from these
    # repositories is later installed with sudo by 10-themesAndGrub.sh).
    if [ -n "$github_user" ] && { [ ${#github_user} -gt 39 ] || ! [[ "$github_user" =~ ^[A-Za-z0-9]([A-Za-z0-9]|-[A-Za-z0-9])*$ ]]; }; then
        echo -e "${C_RED}Invalid GitHub username: '$github_user'. Fix GITHUB_USER in .env.${C_RESET}" >&2
        exit 1
    fi

    failed_clones=()
    if [ -z "$github_user" ]; then
        echo -e "${C_YELLOW}GITHUB_USER not set. Skipping: ${missing[*]}${C_RESET}"
    else
        ensure_command git
        for repo in "${missing[@]}"; do
            if ! GIT_TERMINAL_PROMPT=0 clone_if_missing "https://github.com/$github_user/$repo.git" "${forks[$repo]}"; then
                echo -e "${C_YELLOW}Could not clone $repo (private repo or unreachable). Continuing with the rest.${C_RESET}" >&2
                failed_clones+=("$repo")
            fi
        done
    fi
fi

# These are working copies: only clean ones are fast-forwarded (see offer_git_updates)
offer_git_updates "Forks pessoais (GitHub)" "${forks[@]}"

if [ ${#failed_clones[@]} -gt 0 ]; then
    echo -e "${C_YELLOW}Could not clone: ${failed_clones[*]}. Authenticate with git/gh or clone them manually if they are private.${C_RESET}" >&2
fi

echo -e "${C_GREEN}Environment setup complete.${C_RESET}"
