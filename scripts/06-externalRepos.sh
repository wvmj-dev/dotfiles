#!/bin/bash
# MENU_DESC: External repos: VSCode, Chrome, Docker, etc
# CATEGORY: PROGRAMS
set -euo pipefail

SCRIPT_DIR="$(dirname "$(realpath "$0")")"
source "$SCRIPT_DIR/lib.sh"
detect_distro

select_items "Repositorios Externos e Softwares Oficiais" \
    "vscode|Visual Studio Code|Editor de codigo (repo oficial Microsoft)|$(pkg_installed_flag code)" \
    "chrome|Google Chrome|Navegador web (repo oficial Google)|$(pkg_installed_flag google-chrome-stable)" \
    "mongodb|MongoDB 8.0|Servidor MongoDB + mongosh (repo oficial)|$(pkgs_all_installed_flag mongodb-org mongodb-mongosh)" \
    "docker-engine|Docker Engine|docker-ce, cli, buildx, compose e servico|$(pkgs_all_installed_flag docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)" \
    "docker-desktop|Docker Desktop|App grafico oficial do Docker|$(pkg_installed_flag docker-desktop)"

if [ ${#SELECTED_ITEMS[@]} -eq 0 ]; then
    echo -e "${C_YELLOW}Nenhum programa de repositorio externo selecionado.${C_RESET}"
    exit 0
fi

ensure_command curl curl curl
ensure_command wget wget wget

# Only-missing mode: an existing repository file is kept as it is (it may have been edited
# or disabled on purpose). Returns 0 when the file may be written.
may_write() {
    if only_missing && [ -f "$1" ]; then
        keep_existing "$1"
        return 1
    fi
}

# Whether Docker Engine was already installed before this run (see the service setup below)
docker_preinstalled=0
if installed_package docker-ce > /dev/null; then
    docker_preinstalled=1
fi

packages=()

if is_apt; then
    print_header "Installing external repositories (Ubuntu/Debian)"
    sudo install -m 0755 -d /etc/apt/keyrings

    # Vendor repositories are split by base distribution. UBUNTU_CODENAME also covers
    # Ubuntu derivatives (Mint, Pop!_OS), whose own VERSION_CODENAME is not a vendor suite.
    if [[ " ${ID:-} ${ID_LIKE:-} " == *" ubuntu "* ]]; then
        apt_base="ubuntu"
        apt_suite="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
        mongo_component="multiverse"
    else
        apt_base="debian"
        apt_suite="${VERSION_CODENAME:-}"
        mongo_component="main"
    fi

    # VSCode
    if is_selected vscode; then
        if may_write /etc/apt/sources.list.d/vscode.list; then
            wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | sudo tee /etc/apt/keyrings/packages.microsoft.gpg > /dev/null
            echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" | sudo tee /etc/apt/sources.list.d/vscode.list > /dev/null
        fi
        packages+=(code)
    fi

    # MongoDB 8.0. The server is not published for every release: Debian 13 (trixie) only gets
    # mongosh and the tools, so a release without the server uses the bookworm build, which
    # runs on Debian 13 (as Fedora uses the RHEL 9 one). Offline, bookworm is assumed.
    # (The index is read in full first: grep -q in a pipe could cut curl off mid-download.)
    if is_selected mongodb; then
        mongo_suite="$apt_suite"
        if [ "$apt_base" = "debian" ]; then
            mongo_index="$(curl -fsS "https://repo.mongodb.org/apt/debian/dists/$apt_suite/mongodb-org/8.0/main/binary-amd64/Packages" 2> /dev/null)" || mongo_index=""
            if ! grep -qx 'Package: mongodb-org' <<< "$mongo_index"; then
                mongo_suite="bookworm"
            fi
        fi
        if may_write /etc/apt/sources.list.d/mongodb-org-8.0.list; then
            curl -fsSL https://www.mongodb.org/static/pgp/server-8.0.asc | sudo gpg --yes --dearmor -o /usr/share/keyrings/mongodb-server-8.0.gpg
            echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-8.0.gpg ] https://repo.mongodb.org/apt/$apt_base $mongo_suite/mongodb-org/8.0 $mongo_component" | sudo tee /etc/apt/sources.list.d/mongodb-org-8.0.list > /dev/null
        fi
        packages+=(mongodb-org mongodb-mongosh)
    fi

    # Google Chrome
    if is_selected chrome; then
        if may_write /etc/apt/sources.list.d/google-chrome.list; then
            wget -q -O - https://dl.google.com/linux/linux_signing_key.pub | sudo gpg --yes --dearmor -o /usr/share/keyrings/google-chrome.gpg
            echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" | sudo tee /etc/apt/sources.list.d/google-chrome.list > /dev/null
        fi
        packages+=(google-chrome-stable)
    fi

    # Docker repo is also required by Docker Desktop (depends on docker-ce-cli)
    if is_selected docker-engine || is_selected docker-desktop; then
        if may_write /etc/apt/sources.list.d/docker.list; then
            sudo curl -fsSL "https://download.docker.com/linux/$apt_base/gpg" -o /etc/apt/keyrings/docker.asc
            sudo chmod a+r /etc/apt/keyrings/docker.asc
            echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$apt_base $apt_suite stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
        fi
        if is_selected docker-engine; then
            packages+=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
        fi
    fi

    if [ ${#packages[@]} -gt 0 ] || is_selected docker-desktop; then
        sudo apt-get update
    fi
    if [ ${#packages[@]} -gt 0 ]; then
        install_packages "06 - repositorios externos" "${packages[@]}"
    fi

    # Docker Desktop is only distributed as a standalone package
    if is_selected docker-desktop; then
        if ! dpkg -s docker-desktop &>/dev/null; then
            echo "Baixando Docker Desktop..."
            desktop_pkg="$(mktemp --suffix=.deb)"
            wget -qO "$desktop_pkg" "https://desktop.docker.com/linux/main/amd64/docker-desktop-amd64.deb"
            sudo apt-get install -y "$desktop_pkg"
            rm -f "$desktop_pkg"
        else
            echo -e "${C_YELLOW}Docker Desktop already installed (it updates itself from its own Settings).${C_RESET}"
        fi
    fi

elif is_dnf; then
    print_header "Installing packages via external repositories (Fedora)"

    # dnf5 'config-manager' comes from dnf5-plugins (dnf-plugins-core is the dnf4 one).
    # fedora-workstation-repositories ships the (disabled) Google Chrome repo.
    repo_prereqs=()
    if is_selected chrome || is_selected docker-engine || is_selected docker-desktop; then
        repo_prereqs+=(dnf5-plugins)
    fi
    if is_selected chrome; then
        repo_prereqs+=(fedora-workstation-repositories)
    fi
    if [ ${#repo_prereqs[@]} -gt 0 ]; then
        install_missing_packages "${repo_prereqs[@]}"
    fi

    # VSCode via Microsoft RPM repo
    if is_selected vscode; then
        if may_write /etc/yum.repos.d/vscode.repo; then
            sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc
            echo -e "[code]\nname=Visual Studio Code\nbaseurl=https://packages.microsoft.com/yumrepos/vscode\nenabled=1\nautorefresh=1\ntype=rpm-md\ngpgcheck=1\ngpgkey=https://packages.microsoft.com/keys/microsoft.asc" \
                | sudo tee /etc/yum.repos.d/vscode.repo > /dev/null
        fi
        packages+=(code)
    fi

    # MongoDB Server 8.0 via official repo (RHEL 9 build; MongoDB has no Fedora repo)
    if is_selected mongodb; then
        if may_write /etc/yum.repos.d/mongodb-org-8.0.repo; then
            echo -e "[mongodb-org-8.0]\nname=MongoDB Repository\nbaseurl=https://repo.mongodb.org/yum/redhat/9/mongodb-org/8.0/x86_64/\ngpgcheck=1\nenabled=1\ngpgkey=https://pgp.mongodb.com/server-8.0.asc" \
                | sudo tee /etc/yum.repos.d/mongodb-org-8.0.repo > /dev/null
        fi
        packages+=(mongodb-org mongodb-mongosh)
    fi

    # Google Chrome. Only-missing mode: once Chrome is installed, the repository state is yours.
    if is_selected chrome; then
        if only_missing && installed_package google-chrome-stable > /dev/null; then
            keep_existing "the google-chrome repository state"
        else
            sudo dnf config-manager setopt google-chrome.enabled=1
        fi
        packages+=(google-chrome-stable)
    fi

    # Docker ('addrepo' refuses to overwrite an existing file). Also needed for Docker Desktop,
    # which depends on docker-ce-cli from this repository.
    if is_selected docker-engine || is_selected docker-desktop; then
        if [ ! -f /etc/yum.repos.d/docker-ce.repo ]; then
            sudo dnf config-manager addrepo --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo
        fi
        if is_selected docker-engine; then
            packages+=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
        fi
    fi

    if [ ${#packages[@]} -gt 0 ]; then
        install_packages "06 - repositorios externos" "${packages[@]}"
    fi

    # Docker Desktop is only distributed as a standalone RPM
    if is_selected docker-desktop; then
        if ! rpm -q docker-desktop &>/dev/null; then
            echo "Baixando Docker Desktop..."
            desktop_pkg="$(mktemp --suffix=.rpm)"
            wget -qO "$desktop_pkg" "https://desktop.docker.com/linux/main/amd64/docker-desktop-x86_64.rpm"
            sudo dnf install -y "$desktop_pkg"
            rm -f "$desktop_pkg"
        else
            echo -e "${C_YELLOW}Docker Desktop already installed (it updates itself from its own Settings).${C_RESET}"
        fi
    fi
fi

if is_selected docker-engine; then
    print_header "Enabling Docker Engine"
    # Only-missing mode: a Docker that was already installed keeps its service state and group
    # members (both may be off on purpose); a Docker installed now is set up as usual.
    if only_missing && [ "$docker_preinstalled" -eq 1 ]; then
        keep_existing "the docker service state and group members"
    else
        sudo systemctl enable --now docker

        if ! getent group docker > /dev/null; then
            sudo groupadd docker
        fi
        if ! id -nG "$USER" | grep -qw docker; then
            sudo usermod -aG docker "$USER"
            echo -e "${C_YELLOW}Added $USER to the docker group. Log out and back in to use docker without sudo.${C_RESET}"
        fi
    fi
fi

echo -e "${C_GREEN}External repos and software installed.${C_RESET}"
