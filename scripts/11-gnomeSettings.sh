#!/bin/bash
# MENU_DESC: GNOME extensions, settings and shortcuts
# CATEGORY: CUSTOMIZATION
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro
load_env

# Everything applied here is captured from a configured machine by
# style/gnome/bin/export-gnome-settings.sh.
GNOME_DIR="$DOTFILES_DIR/style/gnome"
TEMP_DIR=""
cleanup() { if [ -n "$TEMP_DIR" ]; then rm -rf "$TEMP_DIR"; fi; }
trap cleanup EXIT

require_gnome

# dconf writes through the session bus, so this must run inside the graphical session
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    echo -e "${C_RED}No D-Bus session found. Run this module from a terminal inside the GNOME session.${C_RESET}" >&2
    exit 1
fi

ensure_command curl curl curl
ensure_command python3 python3 python3   # parses the extensions.gnome.org API response
ensure_command dconf dconf-cli dconf

SHELL_VERSION="$(gnome-shell --version | awk '{ split($3, v, "."); print v[1] }')"

# ─── Extensions ───────────────────────────────────────────────────────────────
print_header "Installing GNOME extensions (GNOME Shell $SHELL_VERSION)"

extension_installed() {
    [ -d "$HOME/.local/share/gnome-shell/extensions/$1" ] || [ -d "/usr/share/gnome-shell/extensions/$1" ]
}

# Downloads the build made for this GNOME Shell version from extensions.gnome.org.
# It runs inside 'if', where set -e is off, so every step checks its own result.
install_from_ego() {
    local uuid=$1 url zip
    url="$(curl -fsS "https://extensions.gnome.org/extension-info/?uuid=${uuid}&shell_version=${SHELL_VERSION}" \
        | python3 -c 'import json, sys; print(json.load(sys.stdin)["download_url"])')" || return 1
    # Only a plain path on extensions.gnome.org is accepted: nothing that could change the
    # host once appended to the base URL (e.g. "@other-host/..." or "//other-host/...")
    if ! [[ "$url" =~ ^/download-extension/[A-Za-z0-9@._-]+\.shell-extension\.zip(\?version_tag=[0-9]+)?$ ]]; then
        echo -e "${C_RED}Unexpected download URL for $uuid: $url${C_RESET}" >&2
        return 1
    fi
    zip="$(mktemp --suffix=.zip)" || return 1
    if ! curl -fsSL -o "$zip" "https://extensions.gnome.org${url}" || ! gnome-extensions install --force "$zip"; then
        rm -f "$zip"
        return 1
    fi
    rm -f "$zip"
}

# Version published on extensions.gnome.org for this GNOME Shell, or nothing (offline, none)
ego_version() {
    curl -fsS "https://extensions.gnome.org/extension-info/?uuid=$1&shell_version=${SHELL_VERSION}" 2> /dev/null \
        | python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])' 2> /dev/null || true
}

# Version in an extension's metadata.json, or 0
metadata_version() {
    python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("version", 0))' "$1" 2> /dev/null || echo 0
}

# Personal extensions (marked as "git:<repo>" in style/gnome/extensions.txt): built with
# './build.sh install' (or 'make install') from the local clone (~/Dev or ~/dev) when
# present, or from a temporary shallow GitHub clone when missing (so module 11 works on its
# own without running module 01 first).
find_local_extension_clone() {
    local repo=$1 base
    for base in "$HOME/Dev/linux_projects/gnome/extensions" "$HOME/dev/linux_projects/gnome/extensions"; do
        if [ -f "$base/$repo/build.sh" ] || [ -f "$base/$repo/Makefile" ]; then
            printf '%s\n' "$base/$repo"
            return 0
        fi
    done
    return 1
}

# Resolves the GitHub owner for a "git:<repo>" extension: GITHUB_USER from .env if set,
# otherwise the subdomain of a "<name>@<owner>.github.io" UUID.
extension_github_owner() {
    local uuid=$1 owner="${GITHUB_USER:-}"
    if [ -z "$owner" ] && [[ "$uuid" == *@*.github.io ]]; then
        owner="${uuid#*@}"
        owner="${owner%.github.io}"
    fi
    if [ -n "$owner" ] && [ ${#owner} -le 39 ] && [[ "$owner" =~ ^[A-Za-z0-9]([A-Za-z0-9]|-[A-Za-z0-9])*$ ]]; then
        printf '%s\n' "$owner"
        return 0
    fi
    return 1
}

# Copies of an own extension installed under an earlier UUID (same name before the '@', an
# older GitHub domain). GNOME would load both, so they are replaced by the current UUID.
previous_uuids() {
    local uuid=$1 dir
    for dir in "$HOME/.local/share/gnome-shell/extensions/${uuid%%@*}@"*; do
        [ -d "$dir" ] && [ "$(basename "$dir")" != "$uuid" ] && basename "$dir"
    done
    return 0
}

declare -A git_repos=()
dnf_packages=()
ego_extensions=()
ego_installed=()
own_missing=()
own_installed=()
# extensions.txt: single source of truth ("[disabled] UUID [package | git:<repo>]").
# Disabled ones are installed the same way: the enabled/disabled lists loaded from
# dconf/shell.ini below keep them off.
while read -r uuid source_spec extra _; do
    if [ "$uuid" = "disabled" ]; then
        uuid="$source_spec"
        source_spec="$extra"
    fi
    if [ -z "$uuid" ] || [[ "$uuid" == \#* ]]; then
        continue
    fi
    if [[ "$source_spec" == git:* ]]; then
        repo="${source_spec#git:}"
        if ! [[ "$repo" =~ ^[A-Za-z0-9._-]+$ ]]; then
            echo -e "${C_RED}Invalid git repository name for $uuid in extensions.txt: '$repo'${C_RESET}" >&2
            exit 1
        fi
        git_repos["$uuid"]="$repo"
        if extension_installed "$uuid"; then
            own_installed+=("$uuid")
        else
            own_missing+=("$uuid")
        fi
    elif [ -n "$source_spec" ] && is_dnf && [ ! -d "$HOME/.local/share/gnome-shell/extensions/$uuid" ]; then
        # Native package (updated by dnf), unless a user-installed copy already takes precedence
        dnf_packages+=("$source_spec")
    elif [ -d "$HOME/.local/share/gnome-shell/extensions/$uuid" ]; then
        ego_installed+=("$uuid")
    elif extension_installed "$uuid"; then
        echo -e "${C_YELLOW}Already installed (system): $uuid${C_RESET}"
    else
        ego_extensions+=("$uuid")
    fi
done < "$GNOME_DIR/extensions.txt"

if [ ${#dnf_packages[@]} -gt 0 ]; then
    install_packages "Extensoes do GNOME (pacotes do Fedora)" "${dnf_packages[@]}"
fi

# User-installed extensions: newer builds on extensions.gnome.org follow the update policy.
# (GNOME Shell also updates these by itself; this makes the update explicit and immediate.)
ego_lines=()
ego_updates=()
for uuid in "${ego_installed[@]}"; do
    current="$(metadata_version "$HOME/.local/share/gnome-shell/extensions/$uuid/metadata.json")"
    latest="$(ego_version "$uuid")"
    if [ -n "$latest" ] && version_gt "$latest" "$current"; then
        ego_lines+=("$uuid v$current -> v$latest")
        ego_updates+=("$uuid")
    else
        echo -e "${C_YELLOW}Already installed: $uuid (v$current)${C_RESET}"
    fi
done
if confirm_updates "Extensoes do GNOME (extensions.gnome.org)" "${ego_lines[@]}"; then
    ego_extensions+=("${ego_updates[@]}")
fi

failed=()
for uuid in "${ego_extensions[@]}"; do
    echo "Installing $uuid from extensions.gnome.org..."
    if ! install_from_ego "$uuid"; then
        echo -e "${C_RED}Could not install $uuid for GNOME Shell $SHELL_VERSION.${C_RESET}" >&2
        failed+=("$uuid")
    fi
done

# Own extensions: a newer version in the local clone (updated by 01-setupEnv.sh) follows
# the update policy
own_lines=()
own_updates=()
for uuid in "${own_installed[@]}"; do
    current="$(metadata_version "$HOME/.local/share/gnome-shell/extensions/$uuid/metadata.json")"
    local_src="$(find_local_extension_clone "${git_repos[$uuid]}")" || local_src=""
    if [ -n "$local_src" ] && [ -f "$local_src/metadata.json" ]; then
        latest="$(metadata_version "$local_src/metadata.json")"
        if version_gt "$latest" "$current"; then
            own_lines+=("$uuid v$current -> v$latest")
            own_updates+=("$uuid")
            continue
        fi
    fi
    echo -e "${C_YELLOW}Already installed: $uuid (v$current)${C_RESET}"
done
if confirm_updates "Extensoes proprias (clones do GitHub)" "${own_lines[@]}"; then
    own_missing+=("${own_updates[@]}")
fi

for uuid in "${own_missing[@]}"; do
    repo="${git_repos[$uuid]}"
    mapfile -t previous < <(previous_uuids "$uuid")
    if [ ${#previous[@]} -gt 0 ] && only_missing; then
        keep_existing "$uuid under its earlier UUID (${previous[*]})"
        continue
    fi
    src="$(find_local_extension_clone "$repo")" || src=""
    if [ -z "$src" ]; then
        owner="$(extension_github_owner "$uuid")" || owner=""
        if [ -z "$owner" ]; then
            echo -e "${C_YELLOW}Skipping $uuid: no local clone and no GITHUB_USER configured.${C_RESET}"
            failed+=("$uuid")
            continue
        fi
        ensure_command git git git
        if [ -z "$TEMP_DIR" ]; then
            TEMP_DIR="$(mktemp -d)"
        fi
        src="$TEMP_DIR/$repo"
        rm -rf "${src:?}"
        echo "Cloning $repo from GitHub ($owner/$repo)..."
        if ! GIT_TERMINAL_PROMPT=0 git clone --depth=1 "https://github.com/$owner/$repo.git" "$src"; then
            echo -e "${C_RED}Could not clone $owner/$repo for $uuid.${C_RESET}" >&2
            failed+=("$uuid")
            continue
        fi
    fi
    if [ -f "$src/build.sh" ]; then
        build=(bash "$src/build.sh" install)
    elif [ -f "$src/Makefile" ]; then
        build=(make -C "$src" install)
        ensure_command make
    else
        echo -e "${C_RED}$src has neither build.sh nor Makefile for $uuid.${C_RESET}" >&2
        failed+=("$uuid")
        continue
    fi
    ensure_command msgfmt gettext gettext
    ensure_command glib-compile-schemas libglib2.0-bin glib2
    echo "Installing $uuid from $src..."
    if ! "${build[@]}"; then
        echo -e "${C_RED}Could not build $uuid from $src.${C_RESET}" >&2
        failed+=("$uuid")
        continue
    fi
    # A clone still on an earlier UUID builds that one instead: nothing is removed then
    if ! extension_installed "$uuid"; then
        echo -e "${C_RED}$src did not install $uuid (an older clone with another UUID?). Update the clone and rerun.${C_RESET}" >&2
        failed+=("$uuid")
        continue
    fi
    # The settings live in the extension's schema, not under the UUID, so they carry over
    for old in "${previous[@]}"; do
        echo "Removing $old (replaced by $uuid)..."
        rm -rf "${HOME:?}/.local/share/gnome-shell/extensions/$old"
    done
done

# ─── Extension data files ─────────────────────────────────────────────────────
if compgen -G "$GNOME_DIR/burn-my-windows/profiles/*.conf" > /dev/null; then
    mkdir -p "$HOME/.config/burn-my-windows/profiles"
    if only_missing; then
        # Profiles you already have are kept
        cp --update=none "$GNOME_DIR"/burn-my-windows/profiles/*.conf "$HOME/.config/burn-my-windows/profiles/"
    else
        cp "$GNOME_DIR"/burn-my-windows/profiles/*.conf "$HOME/.config/burn-my-windows/profiles/"
    fi
fi

# ─── Settings ─────────────────────────────────────────────────────────────────
# Desktop, input, power, extension preferences, enabled extensions, dock favorites
# and every shortcut. Loading only sets the listed keys; reruns are harmless.
print_header "Applying GNOME settings and shortcuts"

# Only-missing mode: reads a dconf dump on stdin and keeps only the keys you have not set
# yet ('dconf read' prints nothing for a key still at its default). For enabled-extensions,
# the repository extensions you have neither enabled nor disabled are added to your list.
unset_keys_only() {
    local section="" line key current merged
    while IFS= read -r line; do
        if [[ "$line" =~ ^\[(.*)\]$ ]]; then
            section="${BASH_REMATCH[1]}"
            echo "$line"
            continue
        fi
        if [[ "$line" == \#* ]] || [[ "$line" != *=* ]]; then
            echo "$line"
            continue
        fi
        key="${line%%=*}"
        current="$(dconf read "/$section/$key")"
        if [ -z "$current" ]; then
            echo "$line"
        elif [ "$section/$key" = "org/gnome/shell/enabled-extensions" ]; then
            merged="$(python3 - "$current" "${line#*=}" "$(dconf read /org/gnome/shell/disabled-extensions)" <<'EOF'
import ast, sys

def parse(value):
    value = value.strip()
    if value.startswith("@as"):
        value = value[3:].strip()
    return ast.literal_eval(value) if value else []

current, repo, disabled = (parse(v) for v in sys.argv[1:4])
added = [uuid for uuid in repo if uuid not in current and uuid not in disabled]
if added:
    print(repr(current + added))
EOF
)"
            if [ -n "$merged" ]; then
                echo "$key=$merged"
            fi
        fi
    done
}

skipped=0
for ini in "$GNOME_DIR"/dconf/*.ini; do
    echo "Loading $(basename "$ini")..."
    if only_missing; then
        settings="$(sed "s|@HOME@|$HOME|g" "$ini" | unset_keys_only)"
        # grep -c exits 1 when it counts zero lines
        total="$(grep -c '^[^#[].*=' "$ini")" || total=0
        applied="$(grep -c '^[^#[].*=' <<< "$settings")" || applied=0
        skipped=$((skipped + total - applied))
        dconf load / <<< "$settings"
    else
        sed "s|@HOME@|$HOME|g" "$ini" | dconf load /
    fi
done
if only_missing && [ "$skipped" -gt 0 ]; then
    keep_existing "$skipped GNOME setting(s) you had already set"
fi

if [ ${#failed[@]} -gt 0 ]; then
    echo -e "${C_RED}Settings applied, but these extensions were not installed: ${failed[*]}${C_RESET}" >&2
    echo -e "${C_YELLOW}They may not support GNOME Shell $SHELL_VERSION yet. Rerun this module later or use Extension Manager.${C_RESET}" >&2
    exit 1
fi

echo -e "${C_GREEN}GNOME configured. Log out and back in to load newly installed extensions.${C_RESET}"
