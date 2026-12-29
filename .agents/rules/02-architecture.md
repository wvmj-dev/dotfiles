---
description: Arquitetura e estrutura de pastas do projeto
trigger: always_on
---

# Arquitetura do Projeto

O repositório é projetado em torno de um padrão CLI Menu -> Módulo.

## Estrutura de Diretórios
- `app.sh` (Raiz): **O Ponto de Entrada**. Descobre os módulos dinamicamente, lendo `scripts/*.sh` (exceto `lib.sh`) em ordem alfabética, por isso o prefixo numérico. Renderiza o menu interativo e aceita, em qualquer ordem, `--all` (execução headless) ou `--gui` (interface gráfica, que recebe a política e o modo resolvidos), uma política de versões (`--ask`, `--update` ou `--keep`), um modo de configuração (`--full` ou `--only-missing`), `--beta` (inclui os módulos experimentais) e `--help`; qualquer outra opção é recusada. Resolve o modo (flag > `CONFIG_MODE` do `.env` > `full`) e a política (flag > `UPDATE_POLICY` do `.env` > padrão: `ask` no menu, `keep` no `--all` e no `--only-missing`), mostra os dois no topo do menu e os repassa aos módulos em `DOTFILES_CONFIG_MODE` e `DOTFILES_UPDATE_POLICY`. O `app.sh` NUNCA executa comandos de sistema pesados diretamente; ele apenas delega para os scripts.
- `gui/dotfiles_gui.py`: **a interface gráfica** (Python + GTK 4 + libadwaita + VTE, tudo já instalado no Fedora Workstation: o Ptyxis depende do VTE). Lê os módulos com as mesmas regras do `app.sh` e roda cada um num terminal embutido (VTE), onde a senha do sudo, as perguntas da política de versões, o seletor do 12 e o Ctrl+C funcionam como no menu; "Run All" executa `./app.sh --all --<política>`. Tem a chave "Only What Is Missing" (modo completar; ligada, muda a política para Keep). Segue o estilo do sistema (claro/escuro, cor de destaque, alto contraste) e permite forçar claro ou escuro (preferência em `~/.config/dotfiles/gui.ini`). O menu da janela cria o atalho `~/.local/share/applications/local.dotfiles.Setup.desktop` (ícone `gui/dotfiles.svg`). Sem display, sai com erro e indica o menu do terminal.
- `scripts/NN-nome.sh`: os módulos, onde toda a "mão na massa" acontece. O nome do arquivo deve ter no máximo 24 caracteres (largura da coluna do menu; acima disso é truncado). Cada módulo declara seus metadados no cabeçalho:
  ```bash
  # MENU_DESC: Descricao curta (maximo 44 caracteres; acima disso e truncada no menu)
  # CATEGORY: NOME_DA_SECAO
  ```
  A `CATEGORY` vazia mantém o módulo na seção anterior. Um módulo experimental acrescenta `# STAGE: beta` e uma ou mais linhas de cada um de `# BETA_FUNCTION:`, `# BETA_DOES:`, `# BETA_RISK:` e `# BETA_UNDO:` (o aviso mostrado antes de rodar); sem `--beta`, o `app.sh` e a interface gráfica o escondem. Módulos consecutivos com a mesma `CATEGORY` compartilham um único cabeçalho de seção.
- `scripts/lib.sh`: **O Núcleo Utilitário**, injetado (`source`) no topo de cada módulo. Fornece:
  - Cores: `C_RESET`, `C_RED`, `C_GREEN`, `C_YELLOW`, `C_BLUE`, `C_CYAN`, `C_BOLD`, `C_DIM`.
  - `DOTFILES_DIR`: caminho absoluto da raiz do repositório.
  - Guarda de root: aborta se o módulo for executado como root ou via `sudo`.
  - Trap de erros global (`trap ERR` + `errtrace`): imprime arquivo, linha, comando e status, inclusive para falhas dentro de funções.
  - `print_header "Titulo"`.
  - `detect_distro`: define `PKG_MANAGER` (`apt` ou `dnf`), exige dnf5 no Fedora e Debian 13+ no Debian, e recusa a família RHEL e o Fedora Atomic (Silverblue, Kinoite).
  - `is_apt` / `is_dnf` / `is_debian` (o Debian em si, não o Ubuntu).
  - `admin_group` (`wheel` no Fedora, `sudo` no Debian/Ubuntu) e `has_sudo_access` (o comando existe e a sessão tem o grupo de administrador, ou há credencial do sudo em cache).
  - `is_gnome`, `gnome_only "etapa"` e `require_gnome`: detecção do GNOME (critério em `01-context.md`). `gnome_only` devolve 1 e avisa o que foi pulado; `require_gnome` encerra com sucesso os módulos que só configuram o GNOME (11, 12 e 14).
  - Modo de configuração (`CONFIG_MODE`: `full` ou `missing`, de `DOTFILES_CONFIG_MODE` ou do `.env`): `only_missing` (verdadeiro no modo completar) e `keep_existing "o quê"` (avisa o que foi mantido). Regras de uso em `03-standards.md`, seção 2.2.
  - `ensure_command <cmd> [pkg_apt] [pkg_dnf]`: instala o pacote se o comando não existir.
  - `clone_if_missing <repo> <destino>`.
  - `load_env`: carrega o `.env` da raiz, se existir.
  - `ensure_flathub`: garante o remoto Flathub de sistema, habilitado e sem filtro.
  - `gdm_dconf_dir` e `gdm_dconf_update <pasta>`: pasta de arquivos de chave do banco dconf do GDM (`/etc/dconf/db/gdm.d` no Fedora, compilado por `dconf update`; `/usr/share/gdm/dconf` no Debian/Ubuntu, compilado pelo `generate-config` do `gdm3`) e a compilação depois de uma mudança. Usadas pelos módulos 14 e 16.
  - `ensure_gdkpixbuf`: Python com GdkPixbuf (o que o GNOME usa para desenhar imagens), usado pelos módulos 12 e 15.
  - Escolhas em menu (módulos 15 e 16): `can_choose` (verdadeiro num terminal, fora de uma execução confirmada no `--all --beta`), `choose_option <título> <atual> "nome|descrição"...` (menu numerado; aceita número ou nome, Enter mantém o atual) e `choose_number <pergunta> <atual> <máximo>`; as duas gravam a escolha em `CHOICE`.
  - Seleção múltipla por seção (módulos 04, 05, 06, 09, 13 e 18): `select_items <título> "id|nome|descrição[|instalado[|padrao_all]]"...` (lista numerada com `[opcional]` e `[instalado]`, aceita números/faixas como `1 3 5-8`, `d`/Enter para instalar os padrões da seção — ou todos quando não há opcionais —, `a` para todos incluindo opcionais e `n`/Ctrl+D para pular; no `--all` ou sem terminal, seleciona os itens com `padrao_all=1`; com `DOTFILES_SELECT_ALL=1`, seleciona todos; grava em `SELECTED_ITEMS`), `is_selected <id>`, `pkg_installed_flag`, `pkgs_all_installed_flag`, `cmd_installed_flag` e `flatpak_installed_flag`.
  - Temas via Git: `remote_git_head <repo>` e `install_git_themes <título> <dir_tmp> "nome|repo|pasta|theme|icon"...` (compartilhados entre os módulos 10 e 17).
  - Dependências fracas / recomendadas: `NO_WEAK_DEPS=1` (ou o apelido `DNF_NO_WEAK_DEPS=1`, no `.env` ou definido no módulo, como no 18) passa `--setopt=install_weak_deps=False` ao `dnf install` e `--no-install-recommends` ao `apt-get install` em `install_missing_packages` e `ensure_command`.
  - Módulos experimentais: `beta_notice <arquivo>` (imprime o aviso do cabeçalho) e `confirm_beta` (chamada pelo módulo beta antes de alterar algo: mostra o aviso e exige `sim`; com `DOTFILES_BETA_CONFIRMED=1`, vindo do `--all --beta`, segue sem perguntar; sem terminal, termina sem mudanças).
  - Política de versões (`UPDATE_POLICY`: `ask`, `update` ou `keep`; `ask` sem terminal vira `keep`):
    - `install_packages <titulo> <pacotes...>`: instala os que faltam e oferece as versões novas dos instalados. Separados: `install_missing_packages` (nunca atualiza) e `offer_package_upgrades <titulo> <pacotes...>`. Grupos `@...` são sempre passados ao gerenciador.
    - `install_flatpaks <apps...>`: o mesmo para Flatpaks de sistema.
    - `offer_git_updates <titulo> <pastas...>`: avanço rápido (`merge --ff-only`) de clones atrás da origem; clones com alterações locais ou histórico divergente são só informados.
    - `confirm_updates <titulo> <linhas...>`: imprime as linhas `nome atual -> nova`, o aviso de quebra e decide pela política (retorna 0 para atualizar). Sem linhas, retorna 1 sem imprimir nada.
    - `version_gt <a> <b>`, `record_version <nome> <versao>` e `recorded_version <nome>` (registro em `~/.local/state/dotfiles/versions/` para o que não vem de pacote: temas, fontes, tema do GRUB, Plymouth).
- `style/gnome/`: configuração do GNOME capturada de uma máquina já configurada e aplicada pelo módulo 11:
  - `dconf/*.ini`: chaves do dconf no formato de `dconf dump /` (`keybindings.ini`, `desktop.ini`, `shell.ini`, `apps.ini`). O marcador `@HOME@` é trocado pelo `$HOME` de quem aplica.
  - `extensions.txt`: arquivo único com todas as extensões a instalar, uma por linha (`[disabled] UUID [pacote Fedora | git:<repo>]`). As marcadas `disabled` são instaladas mas ficam desligadas: o que fica ativo é decidido por `enabled-extensions`/`disabled-extensions` em `dconf/shell.ini`. O exportador lista as ativas e as desativadas instaladas pelo usuário (pasta `~/.local/share/gnome-shell/extensions` ou pacote com motivo `User` no dnf5), nunca as que vêm com o sistema, preservando sempre as marcas `git:<repo>`. Tanto o módulo 01 (clonagem em `~/dev/linux_projects/gnome/extensions/`) quanto o 11 (build/instalação com `./build.sh install` ou `make install`, com fallback para clone temporário do GitHub quando não há clone local) leem exclusivamente esse arquivo. Uma cópia instalada com um UUID anterior (mesmo nome antes do `@`, outro domínio do GitHub) é removida depois da instalação, exceto no modo completar, em que fica e a nova não é instalada; uma versão mais nova no `metadata.json` do clone local segue a política de versões.
  - `burn-my-windows/profiles/`: perfis de efeito referenciados pelas configurações da extensão.
  - `gdm-extension/login-layout@wvmj-dev.github.io/`: extensão própria que roda só na tela de login (`"session-modes": ["gdm"]`), instalada pelo módulo 16 (beta). Na lista de usuários, põe hora e data num de oito layouts (`panel-right`/`panel-left`: painel cobrindo metade da tela; `card-right`/`card-left`: cartão numa metade; `band-bottom`/`band-top`: faixa num terço; `clock-above`/`clock-below`: só o relógio, sem fundo), afasta a caixa do usuário (`translation_x`/`translation_y`) e esconde o relógio do painel; na etapa da senha, tudo volta ao padrão. O fundo fica atrás do diálogo (os botões do GNOME ficam por cima) e é de vidro (`Shell.BlurEffect` no modo `BACKGROUND`, sob um tom preto) ou sólido (o fundo da tela de login escurecido). As escolhas são as chaves do schema `org.gnome.shell.extensions.login-layout` (`schemas/`, compilado pelo 16 na instalação), gravadas no banco do GDM. Depende de objetos internos do diálogo de login (`Main.screenShield._dialog._userSelectionBox`), iguais do GNOME 48 ao 51; sem eles, não faz nada.
  - `bin/export-gnome-settings.sh`: gera os três itens acima a partir do GNOME em execução, deixando de fora as extensões desinstaladas (o GNOME as mantém em `enabled-extensions` e guarda as configurações delas; as seções de configuração são reconhecidas pelos caminhos dos schemas das extensões instaladas), filtrando estado da máquina (timestamps, tamanhos de janela) e caminhos de papel de parede, e descartando chaves e valores com cara de segredo ou e-mail (lista o que descartou e aborta se algo suspeito passar). Não edite os `.ini` à mão quando der para reexportar.
- `.github/workflows/check.yml`: CI que roda o `tools/check.sh` a cada push e pull request (ação de checkout fixada por hash, token só de leitura).
- `tools/check.sh`: verificações estáticas do projeto (sintaxe, shellcheck, convenções dos módulos e proteção do GNOME, largura do menu, dados pessoais, emojis). Fica fora de `scripts/` para não virar item do menu.
- `terminal/.zshrc`: copiado para `~/.zshrc` pelo módulo 08, com backup quando o arquivo existente for diferente.
- `.env` (ignorado pelo git) e `.env.example` (modelo versionado): configurações pessoais.

## Módulos
| Módulo | Responsabilidade | sudo | `.env` |
| --- | --- | --- | --- |
| `00-sudoAccess.sh` | Instala o `sudo` se faltar e adiciona o usuário a `sudo`/`wheel`, `adm` e `systemd-journal`; sem sudo, usa o `su` (senha de root) uma única vez. Só adiciona, igual nos dois modos | só `su`, quando falta | - |
| `01-setupEnv.sh` | Cria a estrutura `~/dev` e clona os repositórios pessoais: forks e extensão própria do GNOME (só no GNOME) e tema GRUB | não | `GITHUB_USER` |
| `02-permissions.sh` | Permissão de execução em `app.sh` e nos scripts de `scripts/`, `style/` e `tools/` | não | - |
| `03-update.sh` | Atualiza sistema e Flatpaks conforme a política de versões; avisa sobre firmware (`fwupdmgr`) e reinício pendente | sim | - |
| `04-commonPrograms.sh` | Remove o LibreOffice e, no GNOME, o bloatware do GNOME (no apt, só o que não arrasta outros pacotes), habilita RPM Fusion (no Debian, `contrib`/`non-free`), codecs, driver VA-API da GPU (AMD/Intel) pacotes base (GNOME Tweaks só no GNOME; Ptyxis no GNOME do apt, quando o repositório o tem) e zram (metade da RAM com zstd, prioridade acima da swap em disco, ajustes do kernel em `/etc/sysctl.d/99-zram.conf`) | sim | - |
| `05-flatpakPrograms.sh` | Aplicativos via Flathub (Extension Manager só no GNOME; atualizações conforme a política de versões) | sim | - |
| `06-externalRepos.sh` | Repositórios de fornecedores (VSCode, Chrome, MongoDB, Docker) e Docker Desktop; no Debian sem servidor MongoDB publicado (13), usa o build do bookworm | sim | - |
| `07-gitAndSSH.sh` | Identidade Git global e chave SSH | não | `GIT_USERNAME`, `GIT_EMAIL` |
| `08-terminalAndShell.sh` | zsh, oh-my-zsh, plugins, Spaceship, Nerd Fonts, shell padrão, `.zshrc` | só para trocar o shell | - |
| `09-devEnvironments.sh` | Dependências do Tauri, Rust, eza, uv, Node (fnm), pnpm autônomo, Claude Code, Antigravity CLI e, só no GNOME, as ferramentas para desenvolver extensões (`gettext`, `zip`, `dbus-daemon` e, no Fedora com GNOME 49+, `mutter-devkit`) | sim | - |
| `10-themesAndGrub.sh` | Temas GNOME (Orchis, Tela Circle, Vimix; só no GNOME), GRUB oculto (no Debian, com `splash`), tema GRUB opcional e Plymouth deus_ex | sim | `GRUB_THEME_ARGS` |
| `11-gnomeSettings.sh` | Só no GNOME (`require_gnome`): extensões, configurações do sistema e das extensões, apps fixados e atalhos | só para extensões empacotadas | - |
| `12-wallpaperAndAvatar.sh` | Só no GNOME (`require_gnome`): papel de parede (cópia em `~/.local/share/backgrounds`, chaves via `gsettings`) e foto do usuário (recorte 512x512 com GdkPixbuf, entregue ao AccountsService via `busctl`), escolhidos no seletor do `zenity` ou pelo `.env` | só para instalar o `zenity`, se faltar | `WALLPAPER_IMAGE`, `AVATAR_IMAGE` |
| `13-desktopApps.sh` | Claude Desktop (repositório apt oficial, só Debian/Ubuntu; chave conferida pela impressão digital; grupo `kvm` para o Cowork) e Antigravity IDE (tarball oficial em `~/.local/share/antigravity-ide`, comando `antigravity-ide`, atalho no menu; versão nova lida na página de download e oferecida pela política) | só para o Claude Desktop | - |
| `14-loginScreen.sh` | Só no GNOME (`require_gnome`) e com GDM: tela de login minimalista pelo banco dconf do GDM (tema escuro, ícones, cursor, relógio, touchpad e teclado tirados de `style/gnome/dconf/desktop.ini`, sem logo), no Fedora em `/etc/dconf/db/gdm.d/95-dotfiles` (`dconf update`) e no Debian/Ubuntu em `/usr/share/gdm/dconf/95-dotfiles` (`generate-config`); copia para `/usr/share/icons` os temas de ícones e cursores do `$HOME` (o mutter só procura cursores ali). Fundo e tema do shell ficam de fora (exigiriam recompilar o recurso de tema do gnome-shell) | sim | - |
| `15-loginBackground.sh` | **Beta** (só com `--beta`, pede confirmação): fundo da tela de login com o papel de parede atual desfocado (gaussiano, com Pillow) e escurecido. Recompila o `gnome-shell-theme.gresource` (pacote `gnome-shell`/`gnome-shell-common`) com uma regra `#lockDialogGroup` e a imagem embutida, guarda o original e os valores aplicados (`login-background.conf`) em `/var/lib/dotfiles/` e desfaz com `--restore`. O desfoque e a escuridão vêm das opções (`--blur`, `--darkness`; `--help`), senão do `.env`, senão de um menu (não no `--all`), senão dos valores aplicados. Recusa o Ubuntu (`gdm-theme.gresource`) e versões sem `#lockDialogGroup` | sim | `LOGIN_BLUR`, `LOGIN_DARKNESS` (intensidade do desfoque e do escurecimento) e `WALLPAPER_IMAGE` (se o papel de parede atual não for uma imagem) |
| `16-loginLayout.sh` | **Beta** (só com `--beta`, pede confirmação): layout da tela inicial do login com hora e data (oito layouts, painel de vidro ou sólido, sem o relógio do painel; a etapa da senha fica padrão). Cada escolha vem das opções (`--layout`, `--style`, `--blur`, `--darkness`; `--help`), senão do `.env`, senão de um menu numerado (não no `--all`, confirmado no início para rodar sozinho), senão do valor instalado. Instala a extensão `style/gnome/gdm-extension/` com o schema compilado em `/usr/share/gnome-shell/extensions` e grava a ativação e as escolhas no banco do GDM (`96-dotfiles-login-layout`); recusa versões do GNOME Shell fora do `metadata.json`; desfaz com `--restore` | sim | `LOGIN_LAYOUT`, `LOGIN_PANEL_STYLE`, `LOGIN_PANEL_BLUR`, `LOGIN_PANEL_DARKNESS` |
| `17-umbrielNoctalia.sh` | Fedora (Terra) e Debian 13+/sid `amd64` (`pkg.noctalia.dev`, categoria `NOCTALIA`, aba dedicada na interface gráfica; no `--all` pula automaticamente no GNOME quando o Umbriel não está instalado): instala Umbriel, Noctalia, Luciole, portal Umbriel, `xdg-desktop-portal-gtk`, `xdg-utils`, `nwg-look`, `qt6ct` e utilitários Wayland; instala temas (`Orchis-Dark`, `Tela-circle-dark`, `Vimix-cursors`) e aplica as configurações versionadas em `style/noctalia/` (Umbriel, atalhos, Noctalia, paleta `OrchisDark`, Luciole, GTK3/GTK4, Qt6ct, cursor e `gsettings`) | sim | `WALLPAPER_IMAGE` (opcional, copia para `~/Imagens/wallpapers/wallpaper.jpg` se ainda não existir) |
| `18-minimalGnome.sh` | Fedora e Debian/Ubuntu Minimal (Netinstall): rode primeiro no TTY e reinicie no GNOME antes do 11/12; instala sem dependências fracas/recomendadas (`NO_WEAK_DEPS=1`) e com seleção por seção a base de hardware/rede/áudio/energia (firmware, drivers Mesa OpenGL/Vulkan, Wi-Fi, OpenVPN, Bluetooth + integração GNOME, PipeWire/WirePlumber/PulseAudio/ALSA, impressão/mDNS `cups`+`avahi`, `power-profiles-daemon`, e opcionais de webcam, GPU híbrida e Thunderbolt), GNOME mínimo (`gnome-shell`, `gdm`/`gdm3`, `nautilus`, `ptyxis`, `gnome-control-center`, portal, keyring, `ibus`, GVFS+FUSE, miniaturas, fontes GNOME/web/docs e deps da GUI) e apps básicos do GNOME (`papers` com fallback para `evince`, `loupe`, `gnome-calculator`, `showtime` com fallback para `totem`, `gnome-text-editor`, `gnome-disk-utility`, `gnome-system-monitor`, `file-roller`+`7zip`/`unzip` e `gnome-software`); habilita `gdm`/`gdm3` (checando DM existente) e `graphical.target` e configura o pretty hostname opcional | sim | `PRETTY_HOSTNAME` |

## O Fluxo de Execução

### Interativo (`./app.sh`)
1. O usuário executa `./app.sh` como usuário normal.
2. O `app.sh` descobre os módulos e lê `MENU_DESC` e `CATEGORY` de cada um.
3. O usuário digita o número de um módulo, que é o prefixo do arquivo (`0` ou `00` para o `00-sudoAccess.sh`). A interface gráfica mostra o mesmo número.
4. O `app.sh` invoca `bash scripts/<modulo>.sh`.
5. O módulo importa `lib.sh`, detecta a distro, roda com segurança (`set -euo pipefail`) e retorna um código de saída.
6. O `app.sh` exibe o resultado (`exec_footer`) e volta ao menu.
7. Ctrl+C durante um módulo interrompe apenas o módulo (status 130) e volta ao menu; no prompt do menu, Ctrl+C sai.

### Interface gráfica (`./app.sh --gui`)
1. O `app.sh` resolve a política de versões e executa `gui/dotfiles_gui.py`, que a mostra como valor inicial (Ask, Update ou Keep).
2. A janela lista os módulos por categoria. Cada execução pede confirmação e abre a página de execução, com o módulo (`bash scripts/<modulo>.sh`) num terminal embutido, `DOTFILES_UPDATE_POLICY` com a política escolhida e `DOTFILES_CONFIG_MODE` com o modo ("Run All" passa `--full` ou `--only-missing`).
3. "Stop" envia Ctrl+C ao módulo. Ao terminar, a barra inferior mostra sucesso, interrupção ou o status de erro; fechar a janela com um módulo rodando pede confirmação.
4. Fora do GNOME, um aviso no topo indica que as etapas do GNOME serão puladas (a regra é a do `is_gnome`, consultada no `lib.sh`).

### Módulos experimentais (`--beta`)
1. Sem `--beta`, os módulos com `# STAGE: beta` não existem para o menu, o `--all` e a interface gráfica (o `app.sh` os remove da lista e exporta `DOTFILES_BETA=0`).
2. Com `--beta`, o menu mostra uma linha de aviso no topo e a seção BETA. Rodado pelo menu, pela interface ou direto (`bash scripts/15-...`), o módulo chama `confirm_beta`, que imprime o aviso do cabeçalho e só segue se o usuário digitar `sim`.
3. No `--all --beta`, o `app.sh` imprime o aviso de todos os módulos beta e pede uma única confirmação logo no início, antes do `sudo -v`. Confirmado, exporta `DOTFILES_BETA_CONFIRMED=1` e os módulos beta rodam na sua vez sem perguntar; recusado ou sem terminal, eles saem da lista e o resto roda normalmente.

### Headless (`./app.sh --all`)
1. Grava a execução inteira em `~/.local/state/dotfiles/logs/setup-<data>.log` (pasta 700, os 10 mais recentes são mantidos). Com o `script` do util-linux disponível, o `app.sh` se reexecuta dentro dele (mantém o terminal, as barras de progresso e as cores); sem ele, usa `tee`. Só a saída é gravada, nunca o que é digitado.
2. Checa se a sessão já pode usar o sudo (`has_sudo_access`). Se não pode (Debian instalado com senha de root), roda só o módulo 00, que pede a senha de root, e para pedindo logout e login. Depois, pede a senha do sudo uma única vez e mantém o timestamp ativo em segundo plano enquanto roda. Ao terminar (inclusive por Ctrl+C), invalida as credenciais em cache (`sudo -k`).
3. Executa todos os módulos em ordem, sem limpar a tela, preservando a saída de cada um.
4. A falha de um módulo não interrompe os seguintes. Ao final, lista os módulos que falharam, mostra o caminho do log e sai com código 1 (ou 0 se tudo deu certo).
5. Sem `.env`, os módulos 01 e 07 perguntam os dados no terminal: o 01 permite pular, o 07 oferece a identidade já gravada no `~/.gitconfig` (Enter a mantém) e só a exige quando não há nenhuma. O 12 não abre o seletor de arquivos (o `app.sh` exporta `DOTFILES_RUN_ALL=1`): mantém o papel de parede e a foto atuais e avisa qual chave do `.env` falta.
6. A política de versões padrão é `keep`: só instala o que falta e lista o que tem versão nova. `--all --ask` pergunta uma vez por grupo; `--all --update` atualiza tudo.

### Modo completar (`--only-missing`)
Para máquinas já configuradas em parte. O que cada módulo faz de diferente:
- 01: clona só os forks que faltam (sem forks faltando, nem pede o `GITHUB_USER`; isso vale nos dois modos).
- 04: não remove nenhum programa (LibreOffice, bloatware do GNOME).
- 06: não regrava arquivos de repositório existentes; com o Chrome instalado, não mexe no estado do repositório dele; serviço e grupo do Docker só se o `docker-ce` foi instalado nesta execução.
- 07: mantém `user.name`, `user.email`, `init.defaultBranch` e `color.ui` já definidos, sem perguntar.
- 08: mantém o `~/.zshrc` existente e o shell padrão (exceto se o zsh foi instalado nesta execução).
- 10: não muda `GRUB_TIMEOUT`/`GRUB_TIMEOUT_STYLE` (e não regenera o `grub.cfg` sem mudança), mantém um `GRUB_THEME` que o projeto não instalou e a tela de boot atual.
- 11: carrega só as chaves que o usuário ainda não definiu (`dconf read` vazio); em `enabled-extensions`, acrescenta as extensões do repositório que não estão ativas nem em `disabled-extensions`; não sobrescreve perfis do Burn My Windows.
- 12: mantém um papel de parede definido (chave `picture-uri` no dconf) e uma foto existente no AccountsService.
- 14: sem o arquivo do projeto no banco do GDM, mantém a tela de login como está; com ele, não o regrava e só copia os temas que faltam.
- 15 (beta): com o recurso de tema ainda original, mantém o fundo atual da tela de login.
- 16 (beta): sem a extensão ativada no banco do GDM, mantém o layout atual da tela de login.
- 13: mantém um atalho do Antigravity IDE que já existe; com o Claude Desktop já instalado, não mexe nos grupos (o `kvm` só entra junto com uma instalação nova).
- 00: igual nos dois modos (só adiciona grupos).

## Dependências entre Módulos
- Todo módulo que usa `sudo` depende do acesso que o 00 garante (no Debian instalado com senha de root, o usuário começa sem sudo). O `--all` checa isso antes de começar.
- O 13 instala os apps Desktop das CLIs que o 09 instala (`claude` e `agy`); os dois módulos são independentes.
- O 10 instala o tema GRUB a partir do repositório clonado pelo 01, e o 11 instala as extensões próprias (Hide Cursor Drops, Fast GNOME Menu, Alt Tab Glide e Search Bar) a partir dos clones do 01; sem o clone, o 11 a pula com aviso.
- O 14 copia para o sistema os temas de ícones e cursores que o 10 instala no `$HOME` e lê as chaves de `style/gnome/dconf/desktop.ini`: uma reexportação do GNOME também atualiza a tela de login (rode o 14 de novo). Uma cópia diferente da do `$HOME` segue a política de versões.
- O 15 (beta) usa o papel de parede escolhido no 12 (ou o `WALLPAPER_IMAGE`) e combina com o 14, mas não depende dele. Uma atualização do `gnome-shell` devolve o recurso original: rode o 15 de novo.
- O 16 (beta) usa o formato do relógio que o 14 grava no banco do GDM (24 h, com segundos) e combina com o 14 e o 15, mas não depende deles. O vidro do 16 só aparece com o fundo do 15 atrás (com `LOGIN_BLUR=0`, o papel de parede fica nítido e só o painel desfoca).
- O 05 precisa do `flatpak`, instalado pelo 04 (o `ensure_command` cobre a execução isolada).
- O `.zshrc` copiado pelo 08 é o do uso diário do dono do repositório. Ele coloca no PATH o que o 09 instala (fnm, pnpm em `$PNPM_HOME/bin`, cargo) e carrega cada ferramenta só se ela existir. Mudanças nele devem partir do `~/.zshrc` em uso, sem caminhos `/home/<usuário>`.
- O 11 aplica os temas instalados pelo 10 (`Orchis-Dark`, `Tela-circle-dark`, `Vimix-cursors`) e fixa no dock apps instalados pelo 05 e pelo 06. Se mudar um tema no 10, reexporte as configurações.
- O log do `--all` usa o `script`, que no Fedora vem do pacote `util-linux-script`, instalado pelo 04 (na primeira execução numa máquina nova, o log é feito com `tee`).
- O 11 precisa rodar dentro da sessão gráfica do GNOME (usa o D-Bus da sessão). Extensões novas só carregam depois de logout e login (Wayland). O 12 também (`gsettings` e o seletor do `zenity`).
- O papel de parede e a foto do usuário nunca entram no repositório: o exportador descarta os `picture-uri` e o 12 lê as imagens do `.env` ou do seletor.
