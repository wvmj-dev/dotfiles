# Linux Desktop Automation (Dotfiles Setup)

Coleção de scripts Bash que transforma uma instalação limpa de Linux em um ambiente de desenvolvimento completo: programas, codecs, repositórios oficiais, ferramentas de linguagem, terminal, temas, extensões, configurações e atalhos do GNOME, e bootloader. A ideia é não precisar configurar nada à mão depois.

- **Alvo principal**: Fedora 41 ou superior (dnf5), com GNOME. Validado no Fedora 44.
- **Outros desktops** (KDE, Xfce, COSMIC...): o app detecta o GNOME e, fora dele, pula com um aviso tudo o que é do GNOME (configurações, extensões, temas, GNOME Tweaks, Extension Manager, papel de parede e foto). O resto funciona normalmente.
- **Debian 13 (trixie) ou mais novo, com GNOME**: suportado. Validado num container Debian 13 com apt real (repositórios, chaves e resolução de todos os pacotes), não numa instalação real.
- **Suporte secundário**: Ubuntu e derivados (apt). Validado por simulação num container Ubuntu 24.04.
- **Não suportado**: RHEL, CentOS, Rocky e Alma (o ramo dnf depende de repositórios exclusivos do Fedora) e Fedora Atomic (Silverblue, Kinoite), onde pacotes são aplicados com rpm-ostree.

Todos os módulos são **idempotentes**: rodar de novo não duplica nada e completa o que ficou faltando numa execução interrompida.

## Sumário
- [Requisitos](#requisitos)
- [Início rápido](#início-rápido)
- [Configuração (.env)](#configuração-env)
- [Casos de uso](#casos-de-uso)
- [Módulos](#módulos)
- [O que o projeto altera no sistema](#o-que-o-projeto-altera-no-sistema)
- [Solução de problemas](#solução-de-problemas)
- [Estrutura do projeto](#estrutura-do-projeto)
- [Desenvolvimento](#desenvolvimento)
- [Trabalhando com agentes de IA](#trabalhando-com-agentes-de-ia)
- [Licença](#licença)

## Requisitos
- Usuário comum com permissão de `sudo`. No Debian instalado com senha de root, o usuário fica sem sudo (e o `sudo` pode nem estar instalado): o módulo 00 resolve isso pedindo a senha de root uma vez, e o `--all` o chama sozinho quando precisa. **Não execute como root nem com `sudo ./app.sh`**: os módulos instalam coisas no `$HOME` e pedem `sudo` só quando precisam (o projeto bloqueia a execução como root).
- `git` para clonar o repositório e conexão com a internet.
- Interface gráfica (opcional): Python com GTK 4, libadwaita 1.7+ e VTE. Já vêm no Fedora Workstation; no Debian 13 e no Ubuntu, `sudo apt install python3-gi gir1.2-adw-1 gir1.2-vte-3.91`.
- Fedora Workstation ou Debian 13 com GNOME para a experiência completa. Em outros desktops, as etapas do GNOME são puladas (ver [Módulos](#módulos)). A parte de boot do módulo 10 assume GRUB; sem `/etc/default/grub`, ela é pulada.

## Início rápido
```bash
git clone <url-deste-repositorio> dotfiles
cd dotfiles
cp .env.example .env      # opcional, mas necessário para rodar sem perguntas
$EDITOR .env
./app.sh                  # menu interativo
./app.sh --gui            # ou a interface gráfica
./app.sh --only-missing   # numa máquina já configurada em parte (caso de uso 4)
```
Se o `./app.sh` der "Permissão negada", rode `bash app.sh` uma vez e escolha o módulo `02` (permissões), ou execute `chmod +x app.sh`.

No Debian, se o seu usuário ainda não tem sudo, comece pelo módulo `00` (ou deixe o `./app.sh --all` chamá-lo): ele pede a senha de **root** uma vez; depois faça logout e login. Não use `newgrp sudo` (nem `sg sudo`) no lugar do novo login: os arquivos criados depois ficariam com o grupo `sudo` e editáveis por ele.

## Configuração (.env)
O `.env` fica na raiz, é ignorado pelo git e guarda os dados pessoais. Nenhum dado pessoal fica nos scripts.

| Chave | Usada por | Função | Se estiver vazia |
| --- | --- | --- | --- |
| `GIT_USERNAME` | 07 | `git config --global user.name` | Pergunta no terminal (Enter mantém o atual) |
| `GIT_EMAIL` | 07 | `git config --global user.email` e comentário da chave SSH | Pergunta no terminal (Enter mantém o atual) |
| `GITHUB_USER` | 01, 11 | Dono dos repositórios pessoais clonados (`grub2-theme` e as entradas `git:<repo>` de `style/gnome/extensions.txt`) | No 01: pergunta no terminal (Enter pula); no 11: usa o domínio do UUID |
| `GRUB_THEME_ARGS` | 10 | Argumentos do instalador do tema GRUB (ex: `-b -t tela -s 1080p`) | Não instala tema no GRUB |
| `CONFIG_MODE` | todos | O que fazer com o que o sistema já tem: `full` (aplica a configuração do repositório) ou `missing` (só instala e configura o que falta; ver caso de uso 4) | `full` |
| `NO_WEAK_DEPS` | dnf / apt | Quando `1`, passa `--setopt=install_weak_deps=False` no dnf e `--no-install-recommends` no apt (o módulo 18 sempre usa `1`; `DNF_NO_WEAK_DEPS` também é aceito) | `0` (padrão do sistema) |
| `PRETTY_HOSTNAME` | 18 | Nome legível da máquina (`hostnamectl set-hostname --pretty`) | Pergunta no terminal (Enter pula); no `--all`, mantém o atual |
| `UPDATE_POLICY` | todos | O que fazer com o que já está instalado e tem versão nova: `ask`, `update` ou `keep` (ver caso de uso 5) | Menu: `ask`; `--all`: `keep` |
| `WALLPAPER_IMAGE` | 12 | Imagem do papel de parede (caminho absoluto ou `~/...`) | Abre um seletor de arquivos (Cancelar mantém o atual); no `--all`, mantém o atual |
| `AVATAR_IMAGE` | 12 | Imagem da foto do usuário (caminho absoluto ou `~/...`) | Abre um seletor de arquivos (Cancelar mantém a atual); no `--all`, mantém a atual |
| `LOGIN_BLUR` | 15 (beta) | Raio do desfoque do fundo da tela de login, em pixels (0 a 100; 0 deixa nítido) | Menu para escolher; no `--all`, mantém o atual (primeira vez: `30`) |
| `LOGIN_DARKNESS` | 15 (beta) | Escurecimento do fundo da tela de login, em % (0 a 90) | Menu; no `--all`, o atual (primeira vez: `35`) |
| `LOGIN_LAYOUT` | 16 (beta) | Layout da tela inicial do login: `panel-right`, `panel-left`, `card-right`, `card-left`, `band-bottom`, `band-top`, `clock-above` ou `clock-below` (caso de uso 16) | Menu para escolher; no `--all`, mantém o atual (primeira vez: `panel-right`) |
| `LOGIN_PANEL_STYLE` | 16 (beta) | Painel, cartão ou faixa: `glass` (vidro, desfoca o que está atrás) ou `solid` | Menu; no `--all`, o atual (primeira vez: `glass`) |
| `LOGIN_PANEL_BLUR` | 16 (beta) | Desfoque do vidro, em pixels (0 a 100) | Menu; no `--all`, o atual (primeira vez: `40`) |
| `LOGIN_PANEL_DARKNESS` | 16 (beta) | Quanto o painel escurece, em % (0 a 100) | Menu; no `--all`, o atual (primeira vez: `45`) |

No Fedora, inclua `-b` em `GRUB_THEME_ARGS`: o `/boot` é uma partição separada, e o tema precisa ficar em `/boot/grub2/themes`.

## Casos de uso

### 1. Configurar uma máquina nova do zero, sem supervisão
```bash
cp .env.example .env && $EDITOR .env   # preencha todas as chaves
./app.sh --all
```
**No Debian**, se o seu usuário ainda não tem sudo, a primeira execução do `--all` roda só o módulo 00: ele pede a **senha de root** uma vez, instala o `sudo` se faltar e põe você nos grupos `sudo`, `adm` e `systemd-journal`. Faça logout e login (não `newgrp sudo`) e rode `./app.sh --all` de novo. O resto é igual ao Fedora, com as diferenças do Debian tratadas pelos módulos: `contrib` e `non-free` habilitados (o equivalente do RPM Fusion, para codecs e o driver de vídeo da Intel), `tealdeer` no lugar do `tldr`, `splash` na linha de boot para a tela do Plymouth aparecer e o MongoDB do repositório do Debian 12, que roda no 13 (a MongoDB ainda não publica o servidor para o 13).

- A senha do `sudo` é pedida **uma única vez**, no início, e mantida ativa durante toda a execução. Ao terminar, as credenciais em cache são invalidadas (`sudo -k`).
- Os módulos rodam em ordem (00 a 14), sem limpar a tela, então a saída de cada um fica no histórico do terminal.
- Por padrão o `--all` **não mexe no que já está instalado** (política `keep`): só instala o que falta e lista o que tem versão mais nova. Para ser perguntado, use `./app.sh --all --ask`; para atualizar tudo, `./app.sh --all --update` (caso de uso 5).
- Rode a partir de um terminal **dentro da sessão do GNOME**: os módulos 11 e 12 aplicam as configurações pela sessão gráfica.
- Os módulos experimentais (beta) só entram com `./app.sh --all --beta`. Nesse caso, os avisos de risco de todos eles e **uma única confirmação** (digite `sim`) aparecem logo no início, antes da senha do sudo, e o resto roda sozinho. Recusou? A execução segue sem os módulos beta (caso de uso 16).
- A máquina já está configurada em parte? Use `./app.sh --all --only-missing`: nada é removido e o que você já configurou fica (caso de uso 4).
- Se um módulo falhar, os seguintes continuam. No fim aparece a lista dos módulos com falha, e o comando sai com código `1` (ou `0` se tudo deu certo).
- Sem `.env`, o 01 e o 07 fazem perguntas no meio da execução (Enter pula o 01, que deixa de clonar os repositórios pessoais, e no 07 mantém a identidade já gravada no `~/.gitconfig`). O 12 não abre o seletor de arquivos no `--all`: mantém o papel de parede e a foto atuais e avisa; para escolher, preencha `WALLPAPER_IMAGE` e `AVATAR_IMAGE` ou rode `bash scripts/12-wallpaperAndAvatar.sh` depois.
- **Log completo** de cada execução em `~/.local/state/dotfiles/logs/setup-<data>.log` (pasta só sua, os 10 mais recentes são mantidos); o caminho aparece no resumo final. Leia com `less -R`. Só a saída é gravada: a senha digitada nunca vai para o log.
- Depois de terminar, **faça logout e login** (ou reinicie) para aplicar o shell zsh, o grupo `docker` e as fontes.

### 2. Escolher módulos específicos (menu ou interface gráfica)
```bash
./app.sh
```
Digite o número do módulo, acompanhe a execução, pressione Enter para voltar ao menu e `q` para sair. **Ctrl+C** durante um módulo interrompe só aquele módulo e volta ao menu; no prompt do menu, Ctrl+C sai. `./app.sh --help` mostra as opções. No menu, a política de versões padrão é perguntar (`ask`); `./app.sh --update` ou `./app.sh --keep` mudam isso (caso de uso 5). O resultado (sucesso ou status de erro) aparece ao fim de cada módulo.

**Interface gráfica** (`./app.sh --gui`): uma janela nativa do GNOME (GTK 4 + libadwaita) com os mesmos módulos, agrupados por categoria.
- **Segue o tema do sistema**: claro ou escuro, a cor de destaque e o alto contraste mudam junto com o GNOME, na hora. No menu da janela (botão de três linhas), **System / Light / Dark** força o claro ou o escuro; a escolha fica salva.
- Clique num módulo, confirme, e ele roda num **terminal embutido**: a senha do `sudo`, as perguntas de versão e o seletor de imagens do 12 aparecem ali, como no terminal. **Stop** envia Ctrl+C. No fim, a barra inferior mostra sucesso, interrupção ou o status de erro.
- No topo: a chave **Only What Is Missing** (o modo completar do caso de uso 4; ligada, ela muda a política para Keep), a política de versões (**Ask**, **Update** ou **Keep**; os valores iniciais vêm das flags ou do `.env`), **Run All** (o mesmo que `./app.sh --all`, com log) e **.env** (cria a partir do `.env.example` ou abre para editar).
- **Add to Applications Menu**, no menu da janela, cria o atalho no menu de aplicativos do GNOME; **Open Logs Folder** abre os logs do `--all`.
- Fora do GNOME, um aviso no topo lembra que as etapas do GNOME serão puladas.

### 3. Executar um módulo isolado, sem o menu
```bash
bash scripts/05-flatpakPrograms.sh
```
Útil em scripts próprios ou para repetir uma única etapa. Cada módulo funciona sozinho: dependências básicas (git, curl, flatpak, zsh) são instaladas se faltarem. Os módulos usam `sudo`: num Debian em que o seu usuário ainda não o tem, rode antes o `00`.

**Ativar uma funcionalidade sozinha.** Cada funcionalidade é um módulo: rode só ele, pelo menu (`./app.sh` e o número) ou direto. Sem o menu, a política de versões e o modo vêm de variáveis de ambiente (as mesmas que o `app.sh` repassa), por exemplo `DOTFILES_UPDATE_POLICY=keep DOTFILES_CONFIG_MODE=missing bash scripts/14-loginScreen.sh`.

| Quero só... | Rode | O módulo faz junto |
| --- | --- | --- |
| Dar sudo ao meu usuário (Debian) | `bash scripts/00-sudoAccess.sh` | grupos `adm` e `systemd-journal` |
| Pastas `~/dev` e repositórios pessoais | `bash scripts/01-setupEnv.sh` | - |
| Permissão de execução dos scripts | `bash scripts/02-permissions.sh` | - |
| Atualizar o sistema e os Flatpaks | `bash scripts/03-update.sh` | avisos de firmware e reinício |
| Programas base, codecs e driver de vídeo | `bash scripts/04-commonPrograms.sh` | remove o LibreOffice e o bloatware do GNOME (com `DOTFILES_CONFIG_MODE=missing`, nada é removido); grava a configuração do zram em `/etc` |
| Aplicativos Flatpak | `bash scripts/05-flatpakPrograms.sh` | - |
| VSCode, Chrome, MongoDB e Docker | `bash scripts/06-externalRepos.sh` | - |
| Identidade Git e chave SSH | `bash scripts/07-gitAndSSH.sh` | - |
| Terminal (zsh, oh-my-zsh, fontes) | `bash scripts/08-terminalAndShell.sh` | troca o shell padrão para o zsh |
| Ambientes de desenvolvimento | `bash scripts/09-devEnvironments.sh` | - |
| Temas do GNOME (Orchis, Tela Circle, Vimix) | `bash scripts/10-themesAndGrub.sh` | GRUB oculto, tema do GRUB (só com `GRUB_THEME_ARGS`) e tela de boot Plymouth: hoje não dá para rodar só os temas |
| Extensões, configurações e atalhos do GNOME | `bash scripts/11-gnomeSettings.sh` | - |
| Papel de parede e foto do usuário | `bash scripts/12-wallpaperAndAvatar.sh` | Cancelar no seletor mantém o atual: dá para trocar só um dos dois |
| Claude Desktop e Antigravity IDE | `bash scripts/13-desktopApps.sh` | - |
| Tela de login sem risco (escura, seus ícones, sem logo) | `bash scripts/14-loginScreen.sh` | copia os temas de ícones e cursores para `/usr/share/icons` (rode o 10 antes) |
| **Beta, com risco**: fundo da tela de login com o papel de parede desfocado | `bash scripts/15-loginBackground.sh` (menu para escolher desfoque e escuridão), `bash scripts/15-loginBackground.sh --blur 0 --darkness 20` ou `./app.sh --beta` e o 15 | mostra os riscos e pede `sim` antes; desfaça com `bash scripts/15-loginBackground.sh --restore` (caso de uso 16) |
| **Beta**: layout da tela inicial do login (8 opções: painel, cartão, faixa ou só o relógio, de vidro ou sólido) | `bash scripts/16-loginLayout.sh` (menu para escolher), `bash scripts/16-loginLayout.sh --layout card-left --style glass` ou `./app.sh --beta` e o 16 | `--help` lista as opções; desfaça com `bash scripts/16-loginLayout.sh --restore` (caso de uso 16) |
| Umbriel + Noctalia + Luciole + temas/atalhos (Fedora e Debian 13+) | `bash scripts/17-umbrielNoctalia.sh` (ou aba **Noctalia** em `./app.sh --gui`) | adiciona repositório Terra (Fedora) ou `pkg.noctalia.dev` (Debian 13+/sid), instala portais e aplica configs de `style/noctalia/` |
| Minimal (Netinstall) + GNOME enxuto (Fedora e Debian/Ubuntu) | `bash scripts/18-minimalGnome.sh` | rode primeiro no Netinstall (TTY) e reinicie no GNOME antes dos módulos 11/12; instala base (rede, áudio, Bluetooth, chaveiro, ibus, energia), GNOME mínimo e apps selecionados sem dependências fracas/recomendadas (`NO_WEAK_DEPS=1`), ativa `gdm`/`gdm3` + `graphical.target` e pretty hostname |

Os módulos experimentais (beta) ficam fora do menu, do `--all` e da interface gráfica, a não ser com `--beta`: `./app.sh --beta` (menu), `./app.sh --all --beta` ou `./app.sh --gui --beta`. Rodados direto pelo `bash`, eles mesmos mostram o aviso e pedem confirmação.

### 4. Completar um sistema já configurado (ou uma instalação interrompida)
Para uma instalação interrompida, rode o mesmo módulo (ou o `--all`) de novo. O que já foi feito é detectado e pulado: pacotes instalados, repositórios configurados, clones existentes, fontes, temas, Node LTS e a chave SSH. O que já existe só é atualizado conforme a política de versões (caso de uso 5).

Numa máquina **que você já configurou em parte** (à mão ou com outra ferramenta), use o **modo completar**, que instala e configura só o que falta:
```bash
./app.sh --all --only-missing   # ou ./app.sh --only-missing para escolher os módulos
```
Na interface gráfica, é a chave **Only What Is Missing**. Para deixar como padrão, use `CONFIG_MODE=missing` no `.env`; `--full` volta ao comportamento normal numa execução.

As regras do modo completar:
1. **Instala só o que falta**: pacotes, Flatpaks, repositórios, temas, fontes, ferramentas e extensões que ainda não existem.
2. **Não desinstala nada**: o LibreOffice e o bloatware do GNOME ficam. (A troca do `ffmpeg-free` pelo `ffmpeg` completo continua: ela só acrescenta codecs.)
3. **Não atualiza**: a política de versões passa a ser `keep`, a menos que você escolha outra com `--ask`/`--update` ou no `.env`.
4. **Não sobrescreve**: arquivos só são criados se não existem, e chaves só são gravadas se ainda estão no padrão. O que você personalizou fica.
5. **Ajustes que sempre têm valor ficam como estão** (shell padrão, GRUB, tela de boot, papel de parede, serviço do Docker), exceto quando o programa é instalado na mesma execução: um Docker recém-instalado é habilitado, e um zsh recém-instalado vira o shell padrão.

O que muda em cada módulo:

| Módulo | No modo completar |
| --- | --- |
| 01 | Clona só os forks que faltam; se todos já existem, nem pede o usuário do GitHub |
| 04 | Não remove nenhum programa; instala os que faltam |
| 06 | Mantém os arquivos de repositório que já existem (`vscode.repo` etc.) e o estado do repositório do Chrome se ele já está instalado; serviço e grupo do Docker só são configurados se o Docker foi instalado agora |
| 07 | Mantém nome, e-mail, branch padrão e cores do Git já definidos, sem perguntar; grava só os que faltam |
| 08 | Mantém o seu `~/.zshrc` (cria se não existir) e o shell padrão |
| 10 | Instala os temas que faltam; mantém as configurações do GRUB, um tema do GRUB que você já usa e a tela de boot atual |
| 11 | Instala as extensões que faltam; aplica só as configurações do GNOME que você ainda não definiu; acrescenta à sua lista de extensões ativas as do repositório que você não ativou nem desativou |
| 12 | Mantém o papel de parede e a foto que você já escolheu; só pergunta o que ainda está no padrão |
| 13 | Instala o que falta; mantém um atalho do Antigravity IDE que já existe e, com o Claude Desktop já instalado, os seus grupos (o `kvm` só entra junto com uma instalação nova) |
| 14 | Mantém a tela de login como está, a menos que ela já tenha sido configurada pelo 14 (aí só copia os temas que faltam) |
| 15 (beta) | Mantém o fundo atual da tela de login, a menos que ele já seja o do 15 |
| 16 (beta) | Mantém o layout atual da tela de login, a menos que a extensão do 16 já esteja ativa |
| 00, 02, 03, 05, 09 | Iguais: só instalam ou adicionam o que falta (o 00 só acrescenta grupos) (o 03 só lista as atualizações, pela política `keep`) |

Cada item mantido aparece na saída como "Only-missing mode: keeping ...". Os Flatpaks e pacotes da lista que você desinstalou de propósito voltam a ser instalados (não há como distinguir "nunca instalado" de "removido"); para evitar, rode pelo menu só os módulos que quiser.

### 5. Controlar versões do que já está instalado
Quando um pacote, aplicativo, linguagem, tema, fonte, plugin ou extensão **já está instalado e existe versão mais nova**, o app segue uma de três políticas:

| Política | Como ativar | O que acontece |
| --- | --- | --- |
| `ask` (perguntar) | padrão do menu; `./app.sh --ask` ou `./app.sh --all --ask` | Mostra `versão atual -> versão nova`, avisa que **versões novas podem mudar comportamento ou quebrar recursos** e pergunta. A resposta padrão (Enter) é **manter**. |
| `update` (atualizar) | `./app.sh --update` ou `./app.sh --all --update` | Atualiza tudo o que tiver versão mais nova, mostrando o mesmo aviso. |
| `keep` (manter) | padrão do `--all`; `./app.sh --keep` | Nunca mexe no que já está instalado; só instala o que falta e lista o que poderia ser atualizado. |

Para mudar o padrão, defina `UPDATE_POLICY=ask`, `update` ou `keep` no `.env`; uma flag na linha de comando tem prioridade. A política em uso aparece no topo do menu. Sem um terminal para responder (por exemplo, com a entrada redirecionada), `ask` vira `keep`.

As perguntas são **uma por grupo** (por exemplo, "04 - programas comuns: 6 item(s) com versão mais nova"), e **uma por linguagem**, porque trocar a versão delas é o que mais quebra projetos:

| O que | Como a versão é comparada | Como atualiza |
| --- | --- | --- |
| Pacotes dnf/apt (04, 06, 09, 10, extensões empacotadas no 11) | versão instalada x repositório | `dnf upgrade` / `apt-get install --only-upgrade` só dos itens listados |
| Flatpaks (05) | `flatpak remote-ls --updates` | `flatpak update` dos itens listados |
| Rust | `rustup check` | `rustup update` |
| Node.js | versão padrão do fnm x LTS mais recente | instala o LTS e o define como padrão (pacotes globais do npm ficam na versão anterior) |
| pnpm | versão x registro do npm | `pnpm self-update` |
| uv (instalado pelo script oficial, no ramo apt) | versão x último release | `uv self update` |
| Temas (Orchis, Tela Circle, Vimix), Plymouth e Nerd Fonts | versão registrada x origem (commit ou release) | reinstala a versão nova |
| oh-my-zsh, plugins, Spaceship e seus forks | commits novos no repositório de origem | avanço rápido (`git merge --ff-only`); repositórios com alterações locais ou histórico divergente nunca são tocados |
| Tema do GRUB | commit do fork + opções do `.env` | reinstala |
| Extensões do extensions.gnome.org | versão instalada x publicada para o seu GNOME | baixa e instala a versão nova |

Claude Code, Antigravity CLI e Docker Desktop se atualizam sozinhos; o app só informa que já estão instalados. As versões de temas, fontes e tema do GRUB ficam registradas em `~/.local/state/dotfiles/versions/`; o que foi instalado antes desse registro aparece como versão "desconhecida".

### 6. Manter o sistema atualizado
- Módulo `03`: `dnf upgrade --refresh`, `dnf autoremove` e `flatpak update`, seguindo a política de versões: com `keep` só lista o que há para atualizar; com `ask` mostra a lista e pergunta uma vez para o sistema e uma vez para os Flatpaks. No fim, **avisa** se há atualização de firmware (`fwupdmgr`; aplicar fica a seu critério com `fwupdmgr update`) e se é preciso reiniciar (kernel, glibc etc.).
- No dia a dia, a função `update` do `.zshrc` atualiza pacotes e Flatpaks, limpa o cache e os Flatpaks sem uso e avisa se é preciso reiniciar.

### 7. Configurar identidade Git e chave SSH (módulo 07)
Define nome, e-mail, branch padrão `main` e cores, e gera uma chave `ed25519` em `~/.ssh/id_ed25519` se ainda não existir nenhuma chave pública. Ao final, a chave pública é exibida para você cadastrar no GitHub/GitLab.
A chave é gerada **sem passphrase**, para não travar o modo automático. Se quiser uma, rode depois `ssh-keygen -p -f ~/.ssh/id_ed25519`.

### 8. Restaurar o terminal em outra máquina (módulo 08)
Instala zsh, oh-my-zsh, os plugins (k, autosuggestions, syntax-highlighting, completions), o tema Spaceship e as Nerd Fonts JetBrainsMono e FiraCode. Também define o zsh como shell padrão e copia `terminal/.zshrc` para `~/.zshrc`.
Se o seu `~/.zshrc` for diferente do versionado, um backup é salvo como `~/.zshrc.bak.<data>` antes da cópia. Para versionar mudanças pessoais, edite `terminal/.zshrc` no repositório e rode o 08 de novo.

O `.zshrc` versionado é o que o dono do repositório usa no dia a dia. Além do tema Spaceship (com usuário, máquina e horário no prompt) e do histórico compartilhado de 50 mil linhas, ele traz:
- **Sistema**: `update` (atualização completa), `dnfs`/`dnfi`/`dnfr` (buscar, instalar e remover pacotes), `dnfinfo`, `dnfp` (qual pacote fornece um arquivo), `dnfl` (pacotes instalados, com filtro opcional) e `dnfh` (histórico do dnf).
- **Git**: `gcommit` (add + commit), `gship` (add + commit + push), `gpush`, `gnew` (nova branch), `gsync` (fetch + pull com rebase), `gundo` (desfaz o último commit mantendo as mudanças), `gfix` (emenda o último commit), `glogp` (log em grafo), `gprune` (apaga branches já mescladas) e `gsave` (stash rápido).
- **Atalhos**: `ll` (listagem com o **eza**: cores, ícones e status do git de cada arquivo; usa o `ls` se o eza não estiver instalado), `lt` (árvore de 2 níveis), `..`, `...`, `zshconfig` (edita o `.zshrc`) e `zshreload`.
- **Navegação com o zoxide**: `z <parte do nome>` pula para uma pasta já visitada (ex: `z dotfiles`); `zi` escolhe numa lista interativa.
- **bat**: `bat arquivo` mostra o arquivo com destaque de sintaxe e números de linha; o `cat` continua o original.
- **Ambientes**: PATH de `~/.local/bin`, fnm, pnpm e cargo; inicialização do conda, se ele existir em `~/anaconda3`.

### 9. Preparar ambientes de desenvolvimento (módulos 04, 06, 09 e 13)
- **04**: compiladores, cmake, Python, Java (25 e latest), Maven, MariaDB, SQLite, PostgreSQL e Podman.
- **06**: VSCode, Google Chrome, MongoDB 8.0 (com mongosh), Docker Engine (com buildx e compose), todos de repositórios oficiais e atualizados pelo `dnf upgrade`, e o Docker Desktop.
- **09**: dependências do Tauri, Rust (rustup/cargo), eza, uv (Python), Node.js LTS (fnm; uma versão padrão que você já tenha escolhido é mantida), **pnpm** autônomo (instalador oficial, em `~/.local/share/pnpm`, independente da versão do Node) e duas CLIs de IA pelos instaladores oficiais, ambas em `~/.local/bin` e com atualização automática: **Claude Code** (`claude`) e **Antigravity** (`agy`). O que já estiver instalado é pulado. Os instaladores do pnpm e do Antigravity tentam editar o perfil do shell; eles rodam com um `HOME` temporário para não mexer no `~/.zshrc` gerenciado pelo repositório.
- **13**: os apps Desktop das duas CLIs de IA. O **Claude Desktop** vem do repositório apt oficial da Anthropic (só Debian 12+ e Ubuntu 22.04+; a chave é conferida pela impressão digital publicada e as atualizações chegam pelo apt). No Fedora não há pacote oficial: o módulo avisa e fica o `claude` da linha de comando. Para o Cowork, seu usuário entra no grupo `kvm` (vale no próximo login). O **Antigravity IDE** vem do tarball oficial do Google, instalado em `~/.local/share/antigravity-ide`, com o comando `antigravity-ide` e um atalho no menu de aplicativos. Ele não se atualiza sozinho no Linux: a versão nova é lida na página oficial de download e segue a política de versões (feche o IDE antes de atualizar).

Os bancos de dados são apenas instalados; inicialização e serviços ficam a seu critério (ex: `sudo postgresql-setup --initdb`, `sudo systemctl enable --now mariadb`, `sudo systemctl start mongod`).

### 10. Personalizar o visual e o boot (módulos 01 e 10)
1. Defina `GITHUB_USER` e `GRUB_THEME_ARGS` no `.env`.
2. Rode o **01**: ele clona seus repositórios (forks de extensões e as suas extensões Hide Cursor Drops, Fast GNOME Menu, Alt Tab Glide e Search Bar, só no GNOME, e tema GRUB) para `~/dev/linux_projects/gnome/`.
3. Rode o **10**: ele instala o tema GTK Orchis, os ícones Tela Circle e os cursores Vimix (só no GNOME, pulando os já instalados), oculta o menu do GRUB (`GRUB_TIMEOUT=0`, `GRUB_TIMEOUT_STYLE=hidden`), instala o tema do GRUB e regenera a configuração. Também instala a tela de boot **Plymouth deus_ex** (do pack_2 de [adi1090x/plymouth-themes](https://github.com/adi1090x/plymouth-themes), baixando só esse tema) e reconstrói o initramfs; se ela já for a ativa, nada é feito.
4. Rode o **11** para ativar os temas e o restante das configurações (caso de uso 12).

O `/etc/default/grub` original é salvo uma única vez como `/etc/default/grub.bak`. Para restaurá-lo:
```bash
sudo cp /etc/default/grub.bak /etc/default/grub
sudo grub2-mkconfig -o /boot/grub2/grub.cfg
```
O menu do GRUB continua acessível: no Fedora, ele reaparece automaticamente após uma falha de boot.

### 11. Instalar os aplicativos de desktop (módulo 05)
Via Flathub (atualização automática): Obsidian, Postman, Insomnia, OnlyOffice, Discord, DBeaver, MongoDB Compass, LocalSend, Extension Manager (só no GNOME), Prism Launcher, Zotero, Podman Desktop, Inkscape, Lunacy, Flatseal e Ignition.

### 12. Restaurar extensões, configurações e atalhos do GNOME (módulo 11)
Deixa o GNOME igual ao da máquina de onde as configurações foram capturadas, sem abrir o Settings nem o Extension Manager:
- **Extensões**: instala todas as listadas em `style/gnome/extensions.txt` (arquivo único para todos os tipos de extensão). Ativas hoje: User Themes, Vertical App Grid, Just Perfection, Burn My Windows, Compiz Magic Lamp, Lock Keys, Caffeine, Removable Drive Menu, Copyous (área de transferência), Wiggly, AppIndicator (ícones de bandeja), Hide Cursor Drops, Fast GNOME Menu (menu de energia), Alt Tab Glide (destaque animado no Alt+Tab), USB Notify e Search Bar (barra de busca no estilo do rofi). Uma extensão marcada `disabled` no arquivo é instalada desativada, com as configurações, para você ligar quando quiser (hoje não há nenhuma; a linha `disabled` do logo do Fedora no `shell.ini` só vale no Fedora). Entradas com nome de pacote usam o pacote do Fedora no dnf; entradas sem origem vêm do extensions.gnome.org na versão do seu GNOME Shell; entradas `git:<repo>` (Hide Cursor Drops, Fast GNOME Menu, Alt Tab Glide e Search Bar) são compiladas com `./build.sh install` (ou `make install`) a partir do clone local (ou de um clone temporário do GitHub quando o clone local não existe, sem depender de rodar o 01 antes). Uma cópia com o UUID anterior de uma delas é trocada pela nova. O app padrão *Extensions* (sem pesquisa) é removido pelo módulo 04, ficando apenas o **Extension Manager** (módulo 05).
- **Configurações das extensões**: armazenamento do Copyous, efeitos de janela (incluindo o perfil do Burn My Windows), painel e dock do Just Perfection, grade de apps, tema do shell, animação e sons da Hide Cursor Drops e ações, atalhos, posição e aparência do Fast GNOME Menu. O encaixe de janelas e os atalhos `Super+Esquerda`/`Super+Direita` são os do GNOME.
- **Sistema**: tema escuro, Orchis-Dark, ícones Tela-circle-dark, cursores Vimix, relógio com segundos e dia da semana, número da semana no calendário, porcentagem da bateria, teclado ABNT2 (`br`), touchpad, tempo de inatividade, suspensão, luz noturna, lembretes de pausa e limite de tempo de tela.
- **Dock**: apps fixados (Arquivos, Firefox, Chrome, VSCode, Postman, DBeaver e Terminal).
- **Atalhos**: todos os do sistema e os personalizados, por exemplo `Super+T` para o terminal, `Super+W` para fechar a janela, `Super+E` para a pasta pessoal, `Alt+Super+N` para o Chrome e `Ctrl+Alt+Shift+P`/`R` para desligar/reiniciar. Bloquear (`Super+L`), sair (`Alt+E`), reiniciar (`Alt+R`) e desligar (`Alt+P`) passam pelo Fast GNOME Menu, sem confirmação; os atalhos equivalentes do GNOME ficam vazios.
- **Apps**: preferências e atalhos do terminal Ptyxis e a visualização em ícones do Arquivos (Nautilus).

Rode de um terminal dentro da sessão do GNOME e, no fim, **faça logout e login** para as extensões novas carregarem. Em outro desktop, o módulo avisa e termina sem fazer nada. Rodar de novo não reinstala o que já existe e só reaplica as mesmas chaves. Para que os temas apareçam, o módulo 10 deve ter rodado antes.

O papel de parede e a foto do usuário não ficam no repositório (ele é público, e as imagens são pessoais ou têm direitos autorais): escolha-os com o módulo 12 (caso de uso 14).

### 13. Salvar no repositório as configurações atuais do GNOME
Mudou um atalho, instalou uma extensão ou ajustou algo no Settings? Capture o estado atual:
```bash
bash style/gnome/bin/export-gnome-settings.sh
git diff style/gnome    # revise antes de commitar
```
O exportador regrava `style/gnome/dconf/*.ini`, `extensions.txt` e os perfis do Burn My Windows. No `extensions.txt` entram as extensões ativas e, marcadas como `disabled`, as desativadas que **você** instalou (na sua pasta de extensões ou por um `dnf install` seu); as que vêm com o sistema, como as da sessão GNOME Classic e o logo do Fedora, ficam de fora. Ele pega só seções da lista permitida e descarta estado da máquina (timestamps, tamanhos de janela, último painel aberto), caminhos de papel de parede e credenciais (como as de Wi-Fi corporativo). Caminhos dentro do seu `$HOME` viram o marcador `@HOME@`. Extensões que você desinstalou ficam de fora: o GNOME as mantém na lista de ativas e guarda as configurações delas, mas o exportador remove as duas coisas e lista o que deixou de fora ("Left out (extension not installed)").

Proteção contra vazamento de segredos (o repositório pode ser público):
- Chaves com nome de segredo (`token`, `secret`, `password`, `api-key`, `appid`, `credential`, `oauth`, `cookie`) são descartadas quando guardam texto.
- Valores com formato de credencial são descartados: tokens do GitHub, GitLab e Slack, JWT, chaves privadas, `Authorization`/`Bearer` e `password=` em comandos de atalhos ou de perfis do terminal. E-mails também.
- O que foi descartado aparece numa lista no fim da execução; configure esses itens à mão na máquina nova.
- Se, mesmo assim, um valor suspeito ou o caminho do seu `$HOME` chegar aos arquivos, a exportação para com erro.

As regras são heurísticas: revise sempre o `git diff` antes de commitar.

### 14. Escolher o papel de parede e a foto do usuário (módulo 12)
```bash
./app.sh    # e escolha o 12
```
- Para cada um, abre um seletor de arquivos na sua pasta de imagens. **Cancelar mantém o atual.** Sem ambiente gráfico, o caminho é digitado no terminal (Tab completa).
- Com `WALLPAPER_IMAGE` e `AVATAR_IMAGE` no `.env`, as imagens são aplicadas sem perguntar, inclusive no `--all`.
- **Papel de parede**: como no GNOME Settings, uma cópia vai para `~/.local/share/backgrounds` (o papel de parede continua lá mesmo se o original for movido ou apagado) e é aplicada nos estilos claro e escuro e na tela de bloqueio. Escolher a mesma imagem de novo reaproveita a cópia.
- **Foto do usuário**: o centro da imagem é recortado em quadrado e reduzido para 512x512, o tamanho que o GNOME Settings usa, respeitando a rotação da foto (EXIF). Aparece na tela de login, na tela de bloqueio e no menu do sistema. Não precisa de `sudo`.
- A imagem é aberta pela mesma biblioteca que o GNOME usa para desenhá-la (GdkPixbuf); um arquivo que não seja imagem é recusado com erro antes de qualquer mudança.
- Só no GNOME: em outro desktop, o módulo avisa e termina sem fazer nada.

### 15. Deixar a tela de login com a cara do desktop (módulo 14)
```bash
./app.sh    # e escolha o 14
```
- Tela de login (GDM) minimalista: tema escuro, seus ícones (Tela Circle) e cursores (Vimix), relógio com segundos e dia da semana, touchpad e teclado iguais aos do desktop, e **sem o logo** do Fedora embaixo da lista de usuários.
- Os valores vêm de `style/gnome/dconf/desktop.ini`: depois de reexportar as configurações do GNOME, rode o 14 de novo para levar as mudanças à tela de login.
- Usa o banco de configurações do próprio GDM (o caminho oficial), que sobrevive às atualizações. Fundo e tema do shell na tela de login **não** são alterados: o GNOME não tem configuração para isso, e a troca do recurso de tema do gnome-shell seria desfeita a cada atualização.
- Os temas de ícones e cursores do seu `$HOME` são copiados para `/usr/share/icons`, porque a tela de login não lê a sua pasta pessoal. Rode o 10 antes.
- Aparece na próxima vez que a tela de login abrir (logout ou reinício). Sem GDM (outro gerenciador de login) ou fora do GNOME, o módulo avisa e termina sem fazer nada.

**Só a tela de login, completa (14 e os beta 15 e 16).** Para aplicar só os módulos do GDM, sem rodar o resto:
```bash
bash scripts/14-loginScreen.sh        # sem risco: escura, seus ícones, sem logo (pede o sudo)
bash scripts/15-loginBackground.sh    # beta: fundo com o papel de parede desfocado (mostra os riscos e pede 'sim')
bash scripts/16-loginLayout.sh        # beta: layout com hora e data (mostra os riscos, pede 'sim' e um menu para escolher)
```
Ou pelo menu: `./app.sh --beta` e digite `14`, `15` e `16`, um de cada vez. Os três são independentes: rode só os que quiser. Faça logout para ver o resultado. Para desfazer um beta: `bash scripts/15-loginBackground.sh --restore` ou `bash scripts/16-loginLayout.sh --restore` (caso de uso 16).

### 16. Testar funcionalidades experimentais (beta)
```bash
./app.sh --beta              # menu com a seção BETA
./app.sh --all --beta        # tudo, com os beta (confirmação única no início)
./app.sh --gui --beta        # interface gráfica com os beta
bash scripts/15-loginBackground.sh            # um beta isolado (pede confirmação)
bash scripts/15-loginBackground.sh --help     # opções do 15
bash scripts/15-loginBackground.sh --restore  # desfaz o 15
bash scripts/16-loginLayout.sh --help          # layouts e opções do 16
bash scripts/16-loginLayout.sh --restore       # desfaz o 16
```
O que pode deixar o sistema num estado ruim fica num módulo **experimental**, fora do fluxo normal. Antes de mudar qualquer coisa, ele mostra a **função**, **o que faz** (arquivos e comandos), os **riscos** e **como desfazer**, e só segue se você digitar `sim`. No `--all --beta`, esse aviso aparece no início para todos os módulos beta, com uma única confirmação, para o resto da execução não parar no meio.

**Módulo 15 (beta): fundo da tela de login com o papel de parede desfocado.**
- **Função**: troca a cor sólida da tela de login (GDM) pelo seu papel de parede atual, desfocado e escurecido. Combina com a tela minimalista do 14.
- **O que faz**: o GNOME não tem configuração para o fundo da tela de login; ele vem do CSS embutido em `/usr/share/gnome-shell/gnome-shell-theme.gresource` (regra `#lockDialogGroup`). O módulo extrai esse recurso, acrescenta aos CSS escuro e claro uma regra com a imagem, embute a imagem (1920 px, aberta com GdkPixbuf, com desfoque gaussiano e escurecimento feitos pelo Pillow), recompila com `glib-compile-resources`, confere o resultado e substitui o arquivo com sudo, guardando o original em `/var/lib/dotfiles/gnome-shell-theme.gresource.orig`.
- **Riscos**: o arquivo pertence ao pacote `gnome-shell` (`gnome-shell-common` no Debian), então `rpm -V` passa a acusá-lo e **cada atualização do gnome-shell desfaz a mudança** (rode o 15 de novo). Um recurso incompatível com a versão do GNOME Shell pode deixar a tela de login sem estilo ou preta. Foi validado em containers (montagem do recurso, cópia de segurança e restauração no Fedora 44 e no Debian 13), mas o desenho da tela de login só se confirma no seu próximo logout. Versões sem `#lockDialogGroup` e o Ubuntu são recusados.
- **Como desfazer**: `bash scripts/15-loginBackground.sh --restore`, ou `sudo dnf reinstall gnome-shell` (Debian: `sudo apt-get install --reinstall gnome-shell-common`). Se a tela de login não abrir: **Ctrl+Alt+F3**, entre no terminal, rode um desses comandos e depois `sudo systemctl restart gdm`.
- O papel de parede vem do GNOME (o do estilo escuro); se não for uma imagem, do `WALLPAPER_IMAGE` do `.env`. Trocou o papel de parede? Rode o 15 de novo.
- **Ajustar o desfoque e a escuridão**: o desfoque é o raio do desfoque gaussiano em pixels, de 0 (nítido) a 100 (quase um degradê); a escuridão vai de 0 a 90%. Como no 16, cada valor vem, nesta ordem, da opção do módulo, do `.env` (`LOGIN_BLUR`, `LOGIN_DARKNESS`), de um menu ou do valor já aplicado (na primeira vez, 30 e 35):
  ```bash
  bash scripts/15-loginBackground.sh --help                  # opções
  bash scripts/15-loginBackground.sh                         # menu: digite o número; Enter mantém o atual
  bash scripts/15-loginBackground.sh --blur 0                # papel de parede nítido; a escuridão pelo menu
  bash scripts/15-loginBackground.sh --blur 15 --darkness 20 # tudo, sem menu
  ```
  O 15 guarda os valores aplicados em `/var/lib/dotfiles/login-background.conf`, e é deles que vêm os "atuais" do menu. No `./app.sh --all --beta` nada é perguntado; valores inválidos são recusados antes de qualquer pergunta. Rodar de novo refaz a imagem a partir do original guardado. Com o vidro do 16, `--blur 0` deixa o papel de parede nítido e só o painel desfocado.

**Módulo 16 (beta): layout da tela inicial do login.**
- **Função**: na lista de usuários (a primeira tela, antes de escolher alguém), a hora (com segundos, se o relógio do 14 estiver assim) e a data por extenso ganham destaque num dos oito layouts abaixo, a caixa com foto e nome sai do caminho delas e o relógio do topo some. Ao escolher o usuário, a etapa da senha volta a ser a padrão do GNOME, com o relógio do topo.

  | Layout | Como fica |
  | --- | --- |
  | `panel-right` (padrão na primeira vez) | Painel cobrindo a metade direita, de cima a baixo; usuário no centro da metade esquerda |
  | `panel-left` | O mesmo, espelhado: painel à esquerda, usuário à direita |
  | `card-right` | Cartão arredondado com hora e data no centro da metade direita; usuário na esquerda |
  | `card-left` | O mesmo, espelhado |
  | `band-bottom` | Faixa na largura toda, no terço de baixo da tela; usuário no centro do resto, acima |
  | `band-top` | Faixa no terço de cima; usuário abaixo |
  | `clock-above` | Sem painel: só a hora e a data, grandes, acima do usuário |
  | `clock-below` | Sem painel: hora e data abaixo do usuário |

- **Estilo do painel, do cartão e da faixa**: `glass` (vidro, o padrão) desfoca o que está atrás e põe um tom escuro por cima; `solid` é uma cor opaca, o fundo da tela de login escurecido. O vidro precisa de algo atrás para desfocar: com o fundo do módulo 15, ele vira um vidro fosco sobre o papel de parede; sem o 15, atrás só há a cor do GNOME e ele parece sólido. Uma boa combinação é `LOGIN_BLUR=0` no 15 (papel de parede nítido) com o vidro do 16 (desfocado só atrás do painel).
- **Desfoque e escuridão**: o raio do desfoque do vidro, de 0 a 100 pixels (padrão 40), e quanto o painel escurece, de 0 a 100% (padrão 45; no sólido, 100 é preto).
- **Como escolher**: cada escolha vem, nesta ordem, das opções do módulo, do `.env`, de um menu numerado ou do valor já instalado.
  ```bash
  bash scripts/16-loginLayout.sh --help                                  # lista os layouts e as opções
  bash scripts/16-loginLayout.sh                                         # menu: número ou nome; Enter mantém o atual
  bash scripts/16-loginLayout.sh --layout band-bottom                    # só o layout; o resto pelo menu
  bash scripts/16-loginLayout.sh --layout card-left --style glass --blur 30 --darkness 50   # tudo, sem menu
  ```
  No `.env`, as chaves são `LOGIN_LAYOUT`, `LOGIN_PANEL_STYLE`, `LOGIN_PANEL_BLUR` e `LOGIN_PANEL_DARKNESS` (as que estiverem preenchidas não são perguntadas). No `./app.sh --all --beta`, nada é perguntado, para a execução seguir sozinha: vale o `.env` ou o que já estava instalado. Valores inválidos são recusados antes de qualquer pergunta. Os layouts só de relógio não perguntam o estilo. Para trocar de layout depois, rode o 16 de novo.
- **O que faz**: o CSS do GNOME não cria elementos e o layout da tela de login vem do JavaScript do GNOME Shell. Por isso o módulo instala uma extensão própria (`style/gnome/gdm-extension/`, com um schema de configurações compilado na instalação) que roda **só na tela de login** (`"session-modes": ["gdm"]`), em `/usr/share/gnome-shell/extensions`, e grava a escolha e a ativação no banco do GDM. O vidro usa o mesmo efeito de desfoque do GNOME Shell (`Shell.BlurEffect`). Nenhum arquivo de pacote é alterado.
- **Riscos**: a extensão usa objetos internos do diálogo de login, que podem mudar numa versão nova do GNOME; se sumirem, ela não faz nada, e um erro nela faz o GNOME desligá-la sem impedir o login. Ela declara o GNOME 48 a 51, e o módulo recusa outras versões. Em monitor estreito (retrato) as partes podem se sobrepor; com vários monitores, vale o principal.
- **Validação**: o GNOME Shell 50 rodou de verdade em modo de tela de login num container, com os módulos 14, 15 e 16 aplicados pelo banco do GDM, e as capturas mostraram os oito layouts, o vidro e o sólido, e a etapa da senha como descrito; o menu foi testado num pseudo-terminal. No GNOME 48 (Debian 13) a parte visual foi conferida só pelo código-fonte.
- **Como desfazer**: `bash scripts/16-loginLayout.sh --restore`. Se a tela de login não abrir: **Ctrl+Alt+F3**, entre no terminal, rode esse comando e depois `sudo systemctl restart gdm`.

### 17. Adicionar uma nova etapa de automação
Veja [Desenvolvimento](#desenvolvimento). Basta criar `scripts/NN-nome.sh` com o cabeçalho certo: o menu e o `--all` passam a incluí-lo automaticamente.

### 18. Usar agentes de IA para manter o projeto
Antigravity, Claude Code, Cursor e GitHub Copilot já encontram as regras do projeto. Veja [Trabalhando com agentes de IA](#trabalhando-com-agentes-de-ia).

## Módulos

| Nº | Script | O que faz | sudo |
| --- | --- | --- | --- |
| 00 | `00-sudoAccess.sh` | Dá ao seu usuário o sudo e a leitura de logs: instala o `sudo` se faltar e adiciona os grupos `sudo` (`wheel` no Fedora), `adm` e `systemd-journal`. Sem sudo ainda, pede a senha de root uma vez (`su`). Nunca remove grupos | só via `su`, quando falta |
| 01 | `01-setupEnv.sh` | Cria `~/dev/{linux_projects,personal_projects,college_projects}` e clona os repositórios pessoais: forks e extensão própria do GNOME (só no GNOME) e tema GRUB | não |
| 02 | `02-permissions.sh` | Dá permissão de execução a `app.sh` e aos scripts de `scripts/`, `style/` e `tools/` | não |
| 03 | `03-update.sh` | Atualiza pacotes do sistema e Flatpaks conforme a política de versões, remove dependências órfãs e avisa sobre firmware e reinício | sim |
| 04 | `04-commonPrograms.sh` | Remove LibreOffice e, no GNOME, o bloatware do GNOME; habilita o RPM Fusion (no Debian, `contrib` e `non-free`); instala codecs (ffmpeg completo e grupo multimedia) e o driver de aceleração de vídeo da GPU detectada (AMD ou Intel; NVIDIA só recebe um aviso); permite selecionar por seção (ou instalar tudo da seção) ferramentas de CLI, aplicativos GUI/mídia (VLC, GIMP, OBS Studio, GNOME Tweaks e, no apt com GNOME, Ptyxis), ferramentas de dev/linguagens e bancos de dados/containers; liga o zram e garante o Flathub | sim |
| 05 | `05-flatpakPrograms.sh` | Permite selecionar quais aplicativos Flatpak (Flathub) instalar, ou instalar todos da seção; atualizações seguem a política de versões | sim |
| 06 | `06-externalRepos.sh` | Permite selecionar quais softwares de repositórios oficiais instalar (VSCode, Chrome, MongoDB 8.0, Docker Engine, Docker Desktop) ou todos; configura só os repositórios escolhidos e habilita o Docker quando selecionado | sim |
| 07 | `07-gitAndSSH.sh` | Identidade Git global e chave SSH ed25519 | não |
| 08 | `08-terminalAndShell.sh` | zsh, oh-my-zsh, plugins, Spaceship, Nerd Fonts, shell padrão e `.zshrc` | só para trocar o shell |
| 09 | `09-devEnvironments.sh` | Permite selecionar por item (ou instalar todos): dependências do Tauri e toolchain C, Rust, eza, uv, Node.js LTS (fnm), pnpm autônomo, Claude Code, Antigravity CLI e, no GNOME, ferramentas para extensões (`gettext`, `zip`, `dbus-daemon`, `mutter-devkit`) | sim |
| 10 | `10-themesAndGrub.sh` | Orchis, Tela Circle e Vimix (só no GNOME), GRUB oculto (com `splash` no Debian e `rhgb quiet` no Fedora Minimal), tema GRUB opcional e tela de boot Plymouth deus_ex | sim |
| 11 | `11-gnomeSettings.sh` | Só no GNOME: extensões, configurações do sistema e das extensões, apps do dock e atalhos | só para extensões empacotadas no Fedora |
| 12 | `12-wallpaperAndAvatar.sh` | Só no GNOME: papel de parede e foto do usuário, escolhidos num seletor de arquivos ou pelo `.env` | só para instalar o `zenity` (seletor), se faltar |
| 13 | `13-desktopApps.sh` | Permite selecionar entre Claude Desktop (só Debian/Ubuntu, repositório apt oficial) e Antigravity IDE (tarball oficial em `~/.local/share/antigravity-ide`), ou instalar ambos | só para o Claude Desktop |
| 14 | `14-loginScreen.sh` | Só no GNOME com GDM: tela de login escura, com seus ícones e cursores, relógio, touchpad e teclado do desktop e sem logo | sim |
| 15 | `15-loginBackground.sh` | **Beta** (só com `--beta`; mostra os riscos e pede confirmação): fundo da tela de login com o papel de parede desfocado, recompilando o recurso de tema do GNOME Shell; `--restore` desfaz (caso de uso 16) | sim |
| 16 | `16-loginLayout.sh` | **Beta** (só com `--beta`; mostra os riscos e pede confirmação): layout da tela inicial do login, com hora e data num de oito layouts (painel, cartão, faixa ou só o relógio, de cada lado) e painel de vidro ou sólido, escolhido por opções, `.env` ou menu, por uma extensão que só roda no GDM; `--help` lista as opções e `--restore` desfaz (caso de uso 16) | sim |
| 17 | `17-umbrielNoctalia.sh` | Fedora (Terra) e Debian 13+/sid `amd64` (`pkg.noctalia.dev`; seção `NOCTALIA` no menu e aba **Noctalia** na interface gráfica; no `--all` pula automaticamente no GNOME sem Umbriel): instala Umbriel, Noctalia, Luciole, portal Umbriel, `xdg-desktop-portal-gtk`, `xdg-utils` e utilitários Wayland; instala Orchis-Dark, Tela-circle-dark e Vimix-cursors e aplica as configurações e atalhos de `style/noctalia/` | sim |
| 18 | `18-minimalGnome.sh` | Fedora e Debian/Ubuntu Minimal (Netinstall): rode primeiro no TTY e reinicie no GNOME antes do 11/12; instala sem dependências fracas/recomendadas (`NO_WEAK_DEPS=1`) e com seleção por seção a base de rede/áudio/firmware/Mesa/impressão/energia, GNOME mínimo (core + keyring/`ibus`, Ptyxis, GVFS+FUSE, miniaturas, fontes GNOME/web/docs, deps da GUI) e apps básicos do GNOME (`papers` com fallback para `evince`, `loupe`, `gnome-calculator`, `showtime` com fallback para `totem`, editor de texto, discos, monitor do sistema, `file-roller`+`7zip`/`unzip` e loja); ativa `gdm`/`gdm3` (sem sobrescrever outro DM em silêncio) + `graphical.target` e configura o pretty hostname opcional | sim |

No Fedora, o pacote `malcontent` (controle parental) **não** é removido, porque o GNOME Settings depende dele; sai apenas a interface `malcontent-control`.

**Fora do GNOME**, cada módulo pula a sua parte do GNOME e avisa ("GNOME not detected"): o 01 não clona os forks das extensões, o 04 não remove o bloatware do GNOME (só o LibreOffice) nem instala o GNOME Tweaks, o 05 não instala o Extension Manager, o 10 não instala os temas (GRUB e Plymouth continuam), e o 11, o 12 e o 14 terminam sem fazer nada. O GNOME é detectado quando o GNOME Shell está instalado e a sessão gráfica é GNOME (`XDG_CURRENT_DESKTOP`); rodando por TTY ou SSH, basta o GNOME Shell estar instalado.

## O que o projeto altera no sistema
Transparência sobre tudo o que sai do `$HOME` (no modo completar, do caso de uso 4, nada é removido e o que já existe fica como está):
- **Pacotes**: instalações e remoções via dnf/apt e Flatpak de sistema.
- **Repositórios**: RPM Fusion; `/etc/yum.repos.d/` (`vscode.repo`, `mongodb-org-8.0.repo`, `docker-ce.repo`); habilitação do repositório `google-chrome`; remoto Flathub habilitado e sem filtro; no Debian, `contrib` e `non-free` nas fontes do Debian (backup `.bak` uma vez) e `/etc/apt/sources.list.d/` (`vscode.list`, `mongodb-org-8.0.list`, `google-chrome.list`, `docker.list`, `claude-desktop.list` com a chave em `/usr/share/keyrings/`).
- **Serviços e grupos**: `docker` habilitado e iniciado; seu usuário entra nos grupos `docker`, `kvm` (Claude Desktop), `sudo` ou `wheel`, `adm` e `systemd-journal` (módulo 00). Nenhum grupo é removido.
- **Usuário**: o shell padrão passa a ser o zsh (`usermod --shell`); a foto escolhida no módulo 12 é entregue ao AccountsService, que guarda a cópia dele em `/var/lib/AccountsService/icons/`.
- **Boot**: `/etc/default/grub` (com backup) e `/boot/grub2/grub.cfg`; tema GRUB em `/boot/grub2/themes` (com `-b`); tema Plymouth em `/usr/share/plymouth/themes/deus_ex`, com o initramfs reconstruído; no Debian, `splash` em `GRUB_CMDLINE_LINUX_DEFAULT` e o tema em `/etc/plymouth/plymouthd.conf`.
- **Configurações do GNOME (dconf do seu usuário)**: as chaves de `style/gnome/dconf/*.ini`. Só as chaves listadas são alteradas; o resto fica como está. O módulo 12 altera também o papel de parede (`org.gnome.desktop.background` e `org.gnome.desktop.screensaver`).
- **Tela de login (módulo 14)**: `/etc/dconf/db/gdm.d/95-dotfiles` e o banco compilado `/etc/dconf/db/gdm` no Fedora, ou `/usr/share/gdm/dconf/95-dotfiles` e `/var/lib/gdm3/greeter-dconf-defaults` no Debian e no Ubuntu; cópias dos temas de ícones e cursores em `/usr/share/icons` (Tela-circle, Tela-circle-dark e Vimix-cursors).
- **Fundo da tela de login (módulo 15, beta, só com `--beta` e confirmação)**: substitui `/usr/share/gnome-shell/gnome-shell-theme.gresource`, arquivo do pacote `gnome-shell`, e guarda o original em `/var/lib/dotfiles/gnome-shell-theme.gresource.orig` e os valores de desfoque e escuridão aplicados em `/var/lib/dotfiles/login-background.conf`.
- **Layout da tela de login (módulo 16, beta, só com `--beta` e confirmação)**: a extensão em `/usr/share/gnome-shell/extensions/login-layout@wvmj-dev.github.io` e a chave que a ativa no banco do GDM (`/etc/dconf/db/gdm.d/96-dotfiles-login-layout` no Fedora, `/usr/share/gdm/dconf/96-dotfiles-login-layout` no Debian).
- **No `$HOME`**: `~/dev`, `~/.oh-my-zsh`, `~/.zshrc` (com backup), `~/.local/share/fonts/NerdFonts`, temas em `~/.themes` e `~/.local/share/icons`, extensões em `~/.local/share/gnome-shell/extensions`, `~/.config/burn-my-windows`, cópias dos papéis de parede em `~/.local/share/backgrounds`, `~/.cargo`, `~/.rustup`, `~/.local/share/fnm`, `~/.local/share/pnpm`, Claude Code em `~/.local/bin/claude` e `~/.local/share/claude`, Antigravity em `~/.local/bin/agy`, Antigravity IDE em `~/.local/share/antigravity-ide` (comando `~/.local/bin/antigravity-ide` e atalho `~/.local/share/applications/antigravity-ide.desktop`), logs em `~/.local/state/dotfiles/logs`, versões registradas em `~/.local/state/dotfiles/versions`, preferência de tema da interface gráfica em `~/.config/dotfiles/gui.ini` e o atalho dela em `~/.local/share/applications/local.dotfiles.Setup.desktop` (só se você pedir), `~/.gitconfig` e `~/.ssh`.

## Solução de problemas
- **"No graphical display found"** ou **"The graphical interface needs GTK 4, libadwaita and VTE"** (`--gui`): rode de dentro da sessão gráfica e instale o que a mensagem indicar; o menu do terminal (`./app.sh`) faz o mesmo.
- **Algo falhou no `--all` e a saída já rolou da tela**: veja o log indicado no resumo final (`~/.local/state/dotfiles/logs/`).
- **"[ERRO CRITICO] Falha na execucao do script!"**: a mensagem mostra o arquivo, a linha, o comando e o status. Corrija a causa (rede, repositório fora do ar, pacote renomeado) e rode o módulo de novo.
- **"No match for argument" no dnf**: um pacote foi renomeado ou removido numa nova versão do Fedora. Confira com `dnf repoquery --available <nome>` e atualize a lista no módulo.
- **"Do not run this as root"**: rode como seu usuário, sem `sudo` na frente.
- **"sudo: command not found"** ou **"is not in the sudoers file"** (Debian instalado com senha de root): rode `./app.sh`, escolha o módulo `00` e digite a senha de **root** quando o `su` pedir; depois faça logout e login. O `./app.sh --all` faz isso sozinho.
- **"Debian 13 (trixie) or newer is required"**: o projeto suporta o Debian 13 em diante (a interface gráfica precisa da libadwaita 1.7). Atualize o sistema antes.
- **Claude Desktop pede login toda vez**: ele guarda a sessão no chaveiro do GNOME (`gnome-keyring`); confira se o chaveiro está instalado e desbloqueado.
- **"Fedora 41+ (dnf5) is required"** ou **"Unsupported distribution"**: a distribuição não é suportada (ver o topo deste README).
- **`docker` exige sudo**: faça logout e login para o grupo `docker` valer.
- **O terminal continua no bash**: o novo shell vale a partir do próximo login.
- **O tema do GRUB não foi instalado**: defina `GRUB_THEME_ARGS` e `GITHUB_USER` no `.env` e rode o 01 e o 10.
- **O `--all` parou pedindo dados**: falta alguma chave no `.env` (ver [Configuração](#configuração-env)).
- **"Only-missing mode: keeping ..."**: não é erro. No modo completar, o que você já tinha foi mantido; para aplicar a configuração do repositório nesse item, rode o módulo sem `--only-missing`.
- **"GNOME not detected"**: a sessão gráfica não é o GNOME (ou o GNOME Shell não está instalado), e as etapas do GNOME foram puladas de propósito. Se você está no GNOME, rode de um terminal aberto dentro da sessão.
- **"No D-Bus session found" nos módulos 11 e 12**: rode a partir de um terminal aberto dentro da sessão do GNOME, não por SSH ou TTY.
- **"Could not install <extensão> for GNOME Shell N"**: a extensão ainda não tem versão para o seu GNOME (comum logo após uma atualização do Fedora). As configurações são aplicadas mesmo assim; rode o 11 de novo mais tarde.
- **"[oh-my-zsh] Insecure completion-dependent directories detected"**: pastas da pasta pessoal com o grupo `sudo` e escrita para o grupo, em geral por causa de um `newgrp sudo` antes do `--all`. Num terminal novo, depois de logout e login: `find ~ -xdev -group sudo -exec chgrp -h "$(id -gn)" {} +`, depois `find ~ -xdev -user "$USER" -perm -g+w ! -type l -exec chmod g-w {} +` e `exec zsh`. O módulo 08 já corrige as pastas do oh-my-zsh.
- **Extensões instaladas mas inativas**: faça logout e login (no Wayland o GNOME só carrega extensões novas ao iniciar a sessão).

## Estrutura do projeto
```text
.
├── app.sh                  # Ponto de entrada: menu interativo, modo --all e --gui
├── gui/                    # Interface gráfica (dotfiles_gui.py) e o ícone dela
├── scripts/
│   ├── lib.sh              # Biblioteca compartilhada (cores, distro, helpers, trap de erros)
│   └── NN-nome.sh          # Módulos, executados em ordem numérica
├── terminal/.zshrc         # Configuração do zsh (copiada pelo módulo 08)
├── style/gnome/
│   ├── dconf/*.ini         # Configurações do sistema, extensões, dock e atalhos (módulo 11)
│   ├── extensions.txt      # Extensões a instalar (UUID e pacote Fedora, se houver)
│   ├── burn-my-windows/    # Perfis de efeito da extensão Burn My Windows
│   ├── gdm-extension/      # Extensão da tela de login (layout do módulo 16, beta)
│   └── bin/                # export-gnome-settings.sh (captura das configurações)
├── .env.example            # Modelo do .env (o .env real é ignorado pelo git)
├── .agents/rules/          # Regras para agentes de IA (fonte de verdade)
├── tools/check.sh          # Verificações estáticas do projeto (não é um módulo)
├── CLAUDE.md               # Ponto de entrada do Claude Code
├── .cursorrules            # Ponto de entrada do Cursor
└── .github/
    ├── copilot-instructions.md  # Ponto de entrada do GitHub Copilot
    └── workflows/check.yml      # CI: roda o tools/check.sh a cada push
```

## Desenvolvimento

### Adicionar um novo módulo
1. Crie `scripts/NN-nome.sh`. O número define a posição no menu e no `--all` e é o que se digita no menu, então não pode repetir (o `tools/check.sh` confere).
2. Use o cabeçalho e o preâmbulo padrão:
   ```bash
   #!/bin/bash
   # MENU_DESC: Descrição curta (máximo 44 caracteres)
   # CATEGORY: SECAO          (vazio = continua na seção anterior)
   set -euo pipefail

   SCRIPT_DIR="$(dirname "$(realpath "$0")")"
   source "$SCRIPT_DIR/lib.sh"
   detect_distro

   print_header "Minha tarefa"
   # ... lógica idempotente
   ```
3. Rode `chmod +x scripts/NN-nome.sh`. Não é preciso editar o `app.sh`.
4. **Passo com risco** (altera arquivos de pacotes, o que o GDM ou o boot carregam etc.)? Faça um módulo experimental: `# MENU_DESC: [BETA] ...`, `# CATEGORY: BETA`, `# STAGE: beta` e pelo menos uma linha de `# BETA_FUNCTION:`, `# BETA_DOES:`, `# BETA_RISK:` e `# BETA_UNDO:` (o aviso, técnico), e chame `confirm_beta` antes de qualquer mudança. Ele só aparece com `--beta`. Regras em `.agents/rules/03-standards.md`, seção 9.

### Funções do `lib.sh`
| Função / variável | Uso |
| --- | --- |
| `detect_distro` | Define `PKG_MANAGER` (`apt`/`dnf`); aborta em distribuições não suportadas |
| `is_apt` / `is_dnf` | Condicionais por gerenciador de pacotes |
| `is_debian` | Verdadeiro no Debian em si (não no Ubuntu), para o que só existe ou só falta lá |
| `admin_group` / `has_sudo_access` | Grupo de administrador da distribuição (`wheel` ou `sudo`) e se esta sessão já pode usar o sudo |
| `is_gnome` | Verdadeiro quando o GNOME é detectado (sem mensagem) |
| `gnome_only "etapa"` | Para etapas do GNOME: `if gnome_only "GNOME Tweaks"; then ...; fi`. Fora do GNOME, avisa o que foi pulado |
| `require_gnome` | Para módulos que só configuram o GNOME: fora dele, encerra o módulo com sucesso |
| `ensure_command cmd [pkg_apt] [pkg_dnf]` | Instala o pacote se o comando não existir |
| `clone_if_missing repo destino` | `git clone` idempotente |
| `load_env` | Carrega o `.env` da raiz |
| `ensure_flathub` | Garante o remoto Flathub de sistema |
| `ensure_gdkpixbuf` | Python com GdkPixbuf, para abrir e gerar imagens como o GNOME |
| `beta_notice` / `confirm_beta` | Aviso de um módulo experimental (lido do cabeçalho) e confirmação por `sim` antes de qualquer mudança |
| `select_items titulo "id\|nome\|desc[|inst[|auto]]"...` | Menu numerado de seleção múltipla por seção (números, faixas, `a`/Enter para todos, `n`/Ctrl+D para pular; no `--all` ou sem terminal, seleciona os itens com `auto=1`; com `DOTFILES_SELECT_ALL=1`, seleciona todos). Grava em `SELECTED_ITEMS` |
| `is_selected id` | Verdadeiro se `id` está em `SELECTED_ITEMS` |
| `NO_WEAK_DEPS` | Quando `1`, adiciona `--setopt=install_weak_deps=False` no dnf e `--no-install-recommends` no apt (`DNF_NO_WEAK_DEPS` também é aceito) |
| `install_packages titulo pacote...` | Instala os pacotes que faltam e oferece as versões novas dos instalados (política de versões) |
| `install_missing_packages pacote...` | Só instala o que falta; nunca atualiza |
| `offer_package_upgrades titulo pacote...` | Só a parte de oferecer versões novas dos instalados |
| `install_flatpaks app...` | O mesmo para Flatpaks |
| `offer_git_updates titulo pasta...` | Oferece avanço rápido de clones git atrás da origem (pula os com alterações locais ou divergentes) |
| `confirm_updates titulo linha...` | Mostra `atual -> nova`, o aviso e decide pela política (`ask` pergunta) |
| `record_version` / `recorded_version` | Registro de versão do que não vem de pacote (temas, fontes) |
| `version_gt a b` | Compara versões (`24.9` < `24.21`) |
| `UPDATE_POLICY` | Política em uso: `ask`, `update` ou `keep` |
| `only_missing` / `CONFIG_MODE` | Verdadeiro no modo completar (`--only-missing`); `CONFIG_MODE` é `full` ou `missing` |
| `keep_existing "o quê"` | Avisa que algo que já existia foi mantido (modo completar) |
| `print_header "Titulo"` | Título visual de etapa |
| `DOTFILES_DIR` | Raiz do repositório |
| `C_GREEN`, `C_YELLOW`, `C_RED`, ... | Cores para mensagens |

### Padrões obrigatórios
- **Fail-fast**: `set -euo pipefail`; nada de `|| true` para esconder erros e nada de comandos críticos encadeados com `&&`.
- **Idempotência**: cheque antes de instalar, clonar, baixar, anexar ou fazer backup.
- **Política de versões**: o que já está instalado nunca é atualizado em silêncio. Use `install_packages`, `install_flatpaks`, `offer_git_updates` ou `confirm_updates`; para o que não vem de pacote, registre a versão com `record_version`. Consultas de versão pela rede nunca podem abortar o módulo (sem rede, a checagem é pulada e o que está instalado é mantido).
- **Modo completar**: toda etapa que remove algo, sobrescreve um arquivo ou muda um ajuste que já existe verifica `only_missing` e, nele, mantém o que existe com `keep_existing` (regras em `.agents/rules/03-standards.md`).
- **GNOME só no GNOME**: módulos que só configuram o GNOME chamam `require_gnome`; etapas do GNOME em outros módulos ficam dentro de `gnome_only`. O `tools/check.sh` falha se um módulo usar `gsettings`, `dconf` ou `gnome-extensions` sem essa proteção.
- **Sem caminhos fixos**: use `$SCRIPT_DIR`, `$DOTFILES_DIR`, `$HOME` e `mktemp`.
- **Sem dados pessoais no código**: use o `.env`.
- **Fedora**: só sintaxe do dnf5 e nomes de pacote validados (detalhes em `.agents/rules/06-fedora.md`).

### Validar mudanças sem tocar no sistema
```bash
bash tools/check.sh                       # sintaxe, shellcheck, convenções, menu, dados pessoais, emojis
dnf repoquery --available <pacote>        # o pacote existe?
dnf install --assumeno <lista de pacotes> # a transação resolve? (sem root)
dnf remove --assumeno <pacote>            # o que mais seria removido? (sem root)
```
O `tools/check.sh` nunca executa módulos nem usa `sudo`. O shellcheck roda num container com a versão fixa 0.11.0 (podman ou docker), para dar o mesmo resultado em qualquer máquina; sem container, usa o shellcheck local. O **CI** (`.github/workflows/check.yml`) roda o mesmo script a cada push e pull request no GitHub.
Módulos que não exigem root (01, 07, 08) podem ser testados com `HOME` apontando para um diretório temporário. O ramo do Debian é validado rodando os módulos num container `debian:13` com apt de verdade e instalações simuladas (receita em `.agents/rules/07-debian.md`). Para ver o comportamento fora do GNOME, rode o módulo com `XDG_CURRENT_DESKTOP=KDE`. Nunca teste o 11 ou o 12 com a sessão D-Bus real: aponte `DBUS_SESSION_BUS_ADDRESS` para um socket inexistente e use `dconf`/`gsettings` falsos (detalhes em `.agents/rules/03-standards.md`). A interface gráfica é testada numa cópia com módulos falsos, num display sem tela (broadway), também descrito lá.

### Commits
Em inglês, no padrão Conventional Commits (`feat:`, `fix:`, `chore:`, `refactor:`, `docs:`), com título curto e corpo explicando o porquê. Detalhes em `.agents/rules/05-security-and-git.md`.

## Trabalhando com agentes de IA
As regras do projeto ficam em `.agents/rules/` (formato do Antigravity, carregadas automaticamente por ele) e cobrem contexto, arquitetura, padrões, backlog, segurança, Fedora e Debian. Cada ferramenta tem seu ponto de entrada:

| Ferramenta | Arquivo | Como carrega as regras |
| --- | --- | --- |
| Antigravity | `.agents/rules/*.md` | Nativamente (`trigger: always_on`) |
| Claude Code | `CLAUDE.md` | Resumo e importação automática (`@`) dos arquivos de regras |
| Cursor | `.cursorrules` | Resumo e indicação dos arquivos de regras |
| GitHub Copilot | `.github/copilot-instructions.md` | Resumo e indicação dos arquivos de regras |

Ao mudar uma regra, edite `.agents/rules/` e, se ela fizer parte do resumo, replique-a nos três pontos de entrada. Itens do `04-backlog.md` só são implementados com aprovação explícita do dono do repositório.

## Licença
Distribuído sob a licença MIT (veja [LICENSE](LICENSE)). Temas, extensões, fontes e instaladores que os scripts baixam (Orchis, Tela Circle, Vimix, deus_ex, extensões do GNOME, Nerd Fonts etc.) não fazem parte do repositório e seguem as licenças de seus próprios autores.
