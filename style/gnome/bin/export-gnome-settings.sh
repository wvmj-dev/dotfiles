#!/bin/bash
# Captures the current GNOME configuration into the repository (style/gnome/):
#   dconf/*.ini               settings applied by scripts/11-gnomeSettings.sh
#   extensions.txt            extensions to install (UUID and Fedora package, when one exists;
#                             outside Fedora the package names already recorded are kept)
#   burn-my-windows/profiles  effect profiles referenced by the extension settings
#
# What is kept out of the repository:
#   - sections outside the allowlists below (accounts, network credentials, recent folders...)
#   - machine state keys (DROP_KEYS: timestamps, window sizes, wallpaper paths)
#   - any key whose name or value looks like a secret or an e-mail (SECRET_KEY_RE,
#     SECRET_VALUE_RE, EMAIL_RE); dropped keys are listed at the end of the run
#   - extensions that are no longer installed: GNOME keeps them in enabled-extensions and
#     keeps their settings; both are left out and listed during the run
#   - the home path, replaced by the @HOME@ placeholder
# The run aborts if a secret-looking value or the home path still reaches the output.
# Heuristics are not a guarantee: always review 'git diff' before committing.
#
# Usage (inside the GNOME session, as your normal user):
#   bash style/gnome/bin/export-gnome-settings.sh
set -euo pipefail

GNOME_DIR="$(realpath "$(dirname "$(realpath "$0")")/..")"
DCONF_DIR="$GNOME_DIR/dconf"
mkdir -p "$DCONF_DIR"

DUMP="$(mktemp)"
DROPPED="$(mktemp)"
trap 'rm -f "$DUMP" "$DROPPED"' EXIT
dconf dump / > "$DUMP"

# ─── Extensions that are no longer installed ──────────────────────────────────
# GNOME keeps an uninstalled extension in enabled-extensions and keeps its settings. Both are
# left out, so the repository only carries extensions that are installed now. An extension's
# settings are found by the schema paths it ships (or by its settings-schema id).
python3 - "$DUMP" <<'EOF'
import ast, glob, json, os, re, subprocess, sys

dump_path = sys.argv[1]
installed = subprocess.run(["gnome-extensions", "list"], capture_output=True, text=True, check=True).stdout.split()
roots = [os.path.expanduser("~/.local/share/gnome-shell/extensions"), "/usr/share/gnome-shell/extensions"]
# The running shell only lists an extension installed in this session after a new login
# (Wayland), so the folders on disk count as well
installed += [os.path.basename(os.path.dirname(m)) for r in roots for m in glob.glob(os.path.join(r, "*", "metadata.json"))]
installed = list(dict.fromkeys(installed))

def schema_paths(xml_file):
    with open(xml_file) as f:
        return [p.strip("/") for p in re.findall(r'path="/(org/gnome/shell/extensions/[^"]+)"', f.read())]

prefixes = set()
for uuid in installed:
    folder = next((os.path.join(r, uuid) for r in roots if os.path.isdir(os.path.join(r, uuid))), None)
    if folder is None:
        continue
    for xml_file in glob.glob(os.path.join(folder, "schemas", "*.gschema.xml")):
        prefixes.update(schema_paths(xml_file))
    try:
        with open(os.path.join(folder, "metadata.json")) as f:
            schema = json.load(f).get("settings-schema")
    except (OSError, ValueError):
        schema = None
    if schema:
        # Packaged extensions keep their schemas in the system folder
        system_xml = f"/usr/share/glib-2.0/schemas/{schema}.gschema.xml"
        if os.path.exists(system_xml):
            prefixes.update(schema_paths(system_xml))
        prefixes.add(schema.replace(".", "/"))

def parse_list(value):
    value = value.strip()
    if value.startswith("@as"):
        value = value[3:].strip()
    return ast.literal_eval(value) if value else []

out, section, skipping, left_out = [], "", False, []
with open(dump_path) as f:
    lines = f.read().split("\n")
for line in lines:
    match = re.fullmatch(r"\[(.*)\]", line)
    if match:
        section = match.group(1)
        skipping = section.startswith("org/gnome/shell/extensions/") and not any(
            section == p or section.startswith(p + "/") for p in prefixes)
        if skipping:
            left_out.append(f"settings in {section}")
    if skipping:
        continue
    if section == "org/gnome/shell" and line.startswith(("enabled-extensions=", "disabled-extensions=")):
        key, value = line.split("=", 1)
        uuids = parse_list(value)
        kept = [u for u in uuids if u in installed]
        left_out += [f"{u} in {key}" for u in uuids if u not in installed]
        line = f"{key}={kept!r}" if kept else f"{key}=@as []"
    out.append(line)
with open(dump_path, "w") as f:
    f.write("\n".join(out))
for item in left_out:
    print(f"Left out (extension not installed): {item}")
EOF

# Keys that hold machine state or personal paths, matched against "section/key"
DROP_KEYS='.*/picture-uri(-dark)?'
DROP_KEYS+='|org/gnome/shell/(app-picker-layout|last-selected-power-profile|welcome-dialog-last-shown-version|command-history|had-bluetooth-devices-setup)'
DROP_KEYS+='|org/gnome/shell/extensions/blur-my-shell/rounded-blur-found'
DROP_KEYS+='|org/gnome/shell/extensions/burn-my-windows/(last-extension-version|prefs-open-count|preview-effect)'
DROP_KEYS+='|org/gnome/shell/extensions/caffeine/(user-enabled|indicator-position-max|cli-toggle|toggle-state)'
DROP_KEYS+='|org/gnome/shell/extensions/tilingshell/last-version-name-installed'
DROP_KEYS+='|org/gnome/shell/extensions/hide-cursor-drops/debug'
DROP_KEYS+='|org/gnome/shell/extensions/just-perfection/support-notifier-showed-version'
DROP_KEYS+='|org/gnome/shell/extensions/fast-gnome-menu/last-action'
DROP_KEYS+='|org/gnome/Ptyxis/window-size'
DROP_KEYS+='|org/gnome/desktop/peripherals/keyboard/numlock-state'
DROP_KEYS+='|org/gnome/nautilus/preferences/migrated-gtk-settings'

# Secret detection (case-insensitive). Extensions, custom shortcuts and terminal
# profiles may store tokens or commands with credentials, so every exported key is checked.
SECRET_KEY_RE='token|secret|passw|api[-_]?key|app[-_]?id|credential|oauth|auth[-_]?key|private[-_]?key|cookie'
SECRET_VALUE_RE='gh[pousr]_[a-z0-9]|github_pat_|glpat-|xox[abprs]-|eyj[a-z0-9_-]+[.]eyj|-----begin|bearer |authorization:|(password|passwd|token|secret|api[-_]?key)='
# Extension UUIDs look like e-mails, so the extension lists are not checked for e-mails
EMAIL_RE='[a-z0-9._%+-]+@[a-z0-9-]+([.][a-z0-9-]+)*[.][a-z][a-z]+'
EMAIL_EXEMPT_KEYS='org/gnome/shell/(enabled|disabled)-extensions'

# $1: output file name, $2: sections to keep (ERE, whole section path)
export_group() {
    local out="$DCONF_DIR/$1" sections=$2
    {
        echo "# Generated by style/gnome/bin/export-gnome-settings.sh. Applied with: dconf load /"
        echo "# @HOME@ is replaced by the home directory of the user applying it."
        awk -v sec_re="^($sections)\$" -v drop_re="^($DROP_KEYS)\$" -v home="$HOME" \
            -v secret_key_re="$SECRET_KEY_RE" -v secret_value_re="$SECRET_VALUE_RE" \
            -v email_re="$EMAIL_RE" -v email_exempt_re="^($EMAIL_EXEMPT_KEYS)\$" -v report="$DROPPED" '
            function replace_all(s, find, repl,    out, i) {
                out = ""
                while ((i = index(s, find)) > 0) {
                    out = out substr(s, 1, i - 1) repl
                    s = substr(s, i + length(find))
                }
                return out s
            }
            function flush() { if (keep && buf != "") printf "\n[%s]\n%s", section, buf }
            /^\[.*\]$/ { flush(); section = substr($0, 2, length($0) - 2); keep = (section ~ sec_re); buf = ""; next }
            keep && index($0, "=") > 0 {
                key = substr($0, 1, index($0, "=") - 1)
                value = tolower(substr($0, index($0, "=") + 1))
                path = section "/" key
                if (path ~ drop_re) next
                # Only text values can hold a secret: booleans and numbers have no quotes
                if (tolower(key) ~ secret_key_re && value ~ /[\047"]/) { print path "  (secret-like key name)" >> report; next }
                if (value ~ secret_value_re)        { print path "  (secret-like value)" >> report; next }
                if (path !~ email_exempt_re && value ~ email_re) { print path "  (e-mail address)" >> report; next }
                buf = buf replace_all($0, home, "@HOME@") "\n"
            }
            END { flush() }
        ' "$DUMP"
    } > "$out"
    echo "Wrote $out"
}

export_group keybindings.ini \
    'org/gnome/desktop/wm/keybindings|org/gnome/shell/keybindings|org/gnome/mutter/keybindings|org/gnome/mutter/wayland/keybindings|org/gnome/settings-daemon/plugins/media-keys(/custom-keybindings/[^/]+)?'

export_group desktop.ini \
    'org/gnome/desktop/(interface|input-sources|peripherals/[^/]+|session|wm/preferences|a11y/[^/]+|break-reminders/[^/]+|screen-time-limits|privacy|sound|search-providers|datetime|calendar)|org/gnome/mutter|org/gnome/settings-daemon/plugins/(color|power)|org/gnome/system/location'

export_group shell.ini \
    'org/gnome/shell|org/gnome/shell/extensions/.+'

export_group apps.ini \
    'org/gnome/Ptyxis(/Shortcuts|/Profiles/[^/]+)?|org/gnome/nautilus/(preferences|list-view|icon-view)|org/gnome/TextEditor'

# ─── Enabled extensions ───────────────────────────────────────────────────────
# Extension sources already recorded in extensions.txt (Fedora package names or git:<repo>).
# git:<repo> entries are always preserved; outside Fedora (Debian, Ubuntu) recorded Fedora
# package names are kept instead of being lost.
declare -A recorded_source=()
if [ -f "$GNOME_DIR/extensions.txt" ]; then
    while read -r first second third _; do
        case "$first" in ''|'#'*) continue ;; esac
        if [ "$first" = disabled ]; then
            first=$second
            second=${third:-}
        fi
        if [ -n "${second:-}" ]; then
            recorded_source["$first"]=$second
        fi
    done < "$GNOME_DIR/extensions.txt"
fi

# Source of an extension: preserved git:<repo>, Fedora package, or nothing (extensions.gnome.org)
extension_package() {
    if [[ "${recorded_source[$1]:-}" == git:* ]]; then
        printf '%s' "${recorded_source[$1]}"
        return 0
    fi
    # An empty result just means "not packaged"; '|| true' keeps that from aborting the export.
    if command -v dnf5 &>/dev/null; then
        if [ -d "/usr/share/gnome-shell/extensions/$1" ]; then
            rpm -qf --qf '%{NAME}' "/usr/share/gnome-shell/extensions/$1" 2>/dev/null || true
        else
            dnf repoquery --available --qf '%{name}\n' \
                --whatprovides "/usr/share/gnome-shell/extensions/$1/metadata.json" 2>/dev/null | head -n1 || true
        fi
    else
        printf '%s' "${recorded_source[$1]:-}"
    fi
}

# $1: "" for an enabled extension or "disabled ", $2: UUID
extension_line() {
    local package
    package="$(extension_package "$2")"
    if [ -n "$package" ]; then
        printf '%-55s %s\n' "$1$2" "$package"
    else
        printf '%s\n' "$1$2"
    fi
}

# A disabled extension is kept in the list when you installed it: it is in your extensions
# folder, or its package was installed by you (dnf reason "User", or marked manual by apt).
# Extensions that come with the system (GNOME Classic, the Fedora logo, Debian's
# gnome-shell-extensions) are left out.
user_installed_extension() {
    local package reason
    [ -d "$HOME/.local/share/gnome-shell/extensions/$1" ] && return 0
    [ -d "/usr/share/gnome-shell/extensions/$1" ] || return 1
    if command -v dnf5 &>/dev/null; then
        package="$(extension_package "$1")"
        [ -n "$package" ] || return 1
        reason="$(dnf repoquery --installed --qf '%{reason}' "$package" 2>/dev/null || true)"
        [ "$reason" = "User" ]
    elif command -v dpkg-query &>/dev/null; then
        # "package: /usr/share/..." or nothing when no package owns the folder
        package="$(dpkg-query -S "/usr/share/gnome-shell/extensions/$1" 2>/dev/null | head -n1 || true)"
        package="${package%%:*}"
        [ -n "$package" ] || return 1
        apt-mark showmanual "$package" 2>/dev/null | grep -qx "$package"
    else
        return 1
    fi
}

{
    echo "# GNOME extensions to install — single source of truth for modules 01 and 11."
    echo "# Generated by style/gnome/bin/export-gnome-settings.sh (can also be edited by hand)."
    echo "# Format: [disabled] UUID [source]"
    echo "#   (no source)              -> extensions.gnome.org"
    echo "#   gnome-shell-extension-*  -> Fedora package on dnf (extensions.gnome.org on apt)"
    echo "#   git:<repo>               -> GitHub repo (built via ./build.sh install or make install;"
    echo "#                               cloned by 01 into ~/Dev/linux_projects/gnome/extensions/<repo>,"
    echo "#                               or cloned temporarily by 11 if the local clone is missing)"
    echo "# \"disabled\" ones are installed but stay off (org/gnome/shell in dconf/shell.ini decides"
    echo "# what is enabled); their settings are exported as well."
    # Enabled ones come from the setting, not from the running shell, which only lists an
    # extension installed in this session after a new login
    dconf read /org/gnome/shell/enabled-extensions | python3 -c '
import ast, sys
value = sys.stdin.read().strip().removeprefix("@as").strip()
print("\n".join(ast.literal_eval(value) if value else []))' | while read -r uuid; do
        if [ -d "$HOME/.local/share/gnome-shell/extensions/$uuid" ] || [ -d "/usr/share/gnome-shell/extensions/$uuid" ]; then
            extension_line "" "$uuid"
        fi
    done
    gnome-extensions list --disabled | while read -r uuid; do
        if user_installed_extension "$uuid"; then
            extension_line "disabled " "$uuid"
        fi
    done
} > "$GNOME_DIR/extensions.txt"
echo "Wrote $GNOME_DIR/extensions.txt"

# ─── Extension data files ─────────────────────────────────────────────────────
BMW_SRC="$HOME/.config/burn-my-windows/profiles"
BMW_DEST="$GNOME_DIR/burn-my-windows/profiles"
if compgen -G "$BMW_SRC/*.conf" > /dev/null; then
    if grep -Eiq "$SECRET_VALUE_RE" "$BMW_SRC"/*.conf; then
        echo "ERROR: a Burn My Windows profile looks like it contains a secret. Not copied." >&2
        exit 1
    fi
    mkdir -p "$BMW_DEST"
    rm -f "$BMW_DEST"/*.conf
    cp "$BMW_SRC"/*.conf "$BMW_DEST/"
    echo "Copied Burn My Windows profiles to $BMW_DEST"
fi

# ─── Safety gates ─────────────────────────────────────────────────────────────
if [ -s "$DROPPED" ]; then
    echo "Not exported (possible secrets or personal data; configure these by hand):" >&2
    sed 's/^/  - /' "$DROPPED" >&2
fi

# Second, independent pass over the written values (not key names, which may legitimately
# contain words like "password", e.g. remember-mount-password=true)
if awk -v re="$SECRET_VALUE_RE" '
        /^#/ || index($0, "=") == 0 { next }
        tolower(substr($0, index($0, "=") + 1)) ~ re { found = 1 }
        END { exit !found }
    ' "$DCONF_DIR"/*.ini; then
    echo "ERROR: a secret-looking value reached $DCONF_DIR. Review and remove it before committing." >&2
    exit 1
fi
if grep -rqF "$HOME" "$DCONF_DIR"; then
    echo "ERROR: the home path is still present in $DCONF_DIR. Review before committing." >&2
    exit 1
fi
echo "Done. Review the changes with 'git diff' before committing."
