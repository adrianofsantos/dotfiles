# Contexto para Claude

Repositório de dotfiles para macOS com nix-darwin + home-manager.
Dois hosts Apple Silicon: **Aang** (MacBook Air, uso secundário) e **Kyoshi** (MacBook Pro, desenvolvimento principal).

## Estrutura do repositório

```
.
├── nix/            # nix-darwin + home-manager: ver "Estrutura dos módulos Nix" abaixo
├── claude/         # fonte de verdade do Claude Code (CLAUDE.md global, skills, hooks, settings.json, statusline): symlink direto via home-common.nix
├── nvim/           # config Neovim/LazyVim: symlink via mkOutOfStoreSymlink, requer `dr` pra ter efeito
├── bpytop/         # config bpytop: symlink via mkOutOfStoreSymlink
├── ghostty/        # config do Ghostty: symlink via mkOutOfStoreSymlink, ver seção "Ghostty"
├── ov/             # config do ov (pager no lugar do less: $PAGER, $MANPAGER, bat, git; flags seguem https://noborus.github.io/ov/): symlink via mkOutOfStoreSymlink. StyleOverStrike/StyleOverLine são obrigatórios pro negrito/sublinhado do man
├── raycast/        # extensions/scripts do Raycast
├── sbx/            # bootstrap.sh: CLAUDE.md global + gitleaks + hook + plugins + statusline dentro de sandbox Docker (sbx)
├── bat/themes/     # tema custom do bat
├── starship.toml   # prompt do shell
└── README.md       # guia canônico de bootstrap (setup em máquina nova)
```

## Estrutura dos módulos Nix

```
nix/
├── flake.nix              # inputs, composição dos hosts e variáveis compartilhadas (bloco let)
├── modules/
│   ├── common.nix         # Base: usuário, pacotes, Homebrew, stateVersion
│   ├── personal.nix       # Proton suite, Claude, fuse-t, talosctl
│   ├── macos-defaults.nix # system.defaults + Touch ID sudo
│   ├── nix-settings.nix   # GC automático (7d), optimise, flakes
│   └── rosetta.nix        # nix-homebrew com Rosetta 2
├── hosts/
│   ├── aang.nix           # Dock + masApps exclusivos (iWork, GarageBand, iMovie); sem casks/brews próprios
│   └── kyoshi.nix         # Dock + casks + brews + taps exclusivos (docker, sbx, steam, homelab tools)
├── git-hooks/pre-commit   # gitleaks, ver seção "Segurança"
├── nix.conf               # rastreado mas não referenciado por nenhum módulo: editar não muda nada
├── user.nix               # dados pessoais, criptografado com git-crypt (template: user.nix.example)
├── home-common.nix        # Base home-manager: shell, git, neovim, starship, atuin, claude configs
├── home-aang.nix          # imports home-common (sem lazydocker, sem docker completions)
└── home-kyoshi.nix        # imports home-common + lazydocker + docker completions
```

## Convenções

- Listas Homebrew (`casks`, `brews`) são **mergeadas automaticamente** pelo módulo system: cada módulo só declara o seu incremento, sem repetir o que já está no common. Itens em ordem alfabética dentro de cada lista
- Valores compartilhados entre os dois hosts em `flake.nix` são extraídos para o bloco `let` como variáveis nomeadas (ex: `hmBackupExt`)
- `nixpkgs.hostPlatform = "aarch64-darwin"` está em `common.nix`: vale para ambos os hosts
- `specialArgs = { inherit self user; }` passa `self.rev` e dados do usuário aos módulos do sistema
- `extraSpecialArgs = { inherit user; }` passa os mesmos dados aos módulos do home-manager
- Dados pessoais (username, email, gpgKey, paths) estão centralizados em `user.nix`: único arquivo a editar ao fazer fork
- `home-manager` usa `lib.mkAfter` para concatenar `initContent` de zsh entre módulos
- ProtonVPN e ProtonDrive usam Login Items nativos do macOS: sem LaunchAgents ou módulos adicionais. `NSAppSleepDisabled` via activation script **não** resolve ícones duplicados no Aang e foi removido.
- Causa raiz da duplicação de processos do Proton (VPN e Drive) após login: o antigo `proton.nix` (removido em `51d95fc`) gravava `~/Library/LaunchAgents/ch.protonvpn.mac.plist` e `~/Library/LaunchAgents/me.proton.drive.plist` diretamente no disco. Remover o módulo do Nix não desfaz esses arquivos: eles continuam carregados pelo `launchd` e disputam com o Login Item nativo do macOS, gerando duas instâncias do mesmo app. Se voltar a acontecer em qualquer máquina, verificar `ls ~/Library/LaunchAgents/ | grep -i proton`; se existir, `launchctl bootout gui/$(id -u)/<label>` e remover o plist.

## Homebrew: Gotchas

- `homebrew.onActivation.autoUpdate` **deve permanecer `false`**: com `true`, o auto-update dentro do `brew bundle` reexecuta o `brew`, e o wrapper do nix-homebrew perde `/opt/homebrew/bin` do `PATH` nessa reexecução: `masApps` falham com `mas installation failed` mesmo já instalados (nix-homebrew#189, fix no PR #194 ainda aberto; acompanhado na issue #50). Com `false`, o nix-darwin passa `HOMEBREW_NO_AUTO_UPDATE=1` ao `brew bundle`
- Consequência: o `upgrade = true` do `dr` só enxerga o índice local dos taps. Sem `brew update` antes, tudo sai `Using` e nada é atualizado. Fluxo escolhido (manual, sem mudar o alias): `brew update` e depois `dr` quando quiser upgrade do Homebrew. Rodar `brew update` como processo separado não dispara o bug
- O próprio Homebrew é gerenciado pelo nix-homebrew (`/opt/homebrew/Library/.homebrew-is-managed-by-nix`): versão pinada pelo input `brew-src` no `flake.lock`, só muda com `nix flake update`. `brew update` atualiza só os taps; `brew --version` mostra `>=4.3.0 (shallow or no git repository)`, a versão real está no `ref` do `brew-src`
- Instalação de `masApps` durante o `dr` (ex: Xcode) pode pedir `Password:` num prompt que mostra o que é digitado: não colar essa saída em chat/issue sem conferir
- `homebrew.onActivation.cleanup = "zap"` remove **qualquer** pacote brew não declarado em nenhum módulo no próximo `dr`: se instalar algo manualmente com `brew install`, declarar no módulo correspondente ou será desinstalado
- `brew cleanup` pode falhar com `Error: No such file or directory @ dir_s_rmdir` durante o `brew bundle` do `dr`: race condition cosmética no cache do Homebrew, não indica falha do upgrade (que já terminou antes do cleanup rodar). Seguro ignorar
- `dr` upgrading ~20 casks/masApps costuma passar dos 5 min default do `sudo` `timestamp_timeout`, causando pedidos repetidos de senha (às vezes com Touch ID falhando e caindo para senha manual). Corrigido via `security.sudo.extraConfig` (`timestamp_timeout=15`) em `macos-defaults.nix`
- `timestamp_timeout=15` só evita prompt repetido dentro do **mesmo terminal**: o default do sudo (`man 5 sudoers`) pra `timestamp_type` é `tty`, cache por terminal + session id, não só por tempo. Rodar `dr` em panes/abas diferentes (ex: herdr, tmux) pede senha de novo mesmo dentro da janela de 15 min. Pra cache único entre todas as sessões do usuário: `Defaults timestamp_type=global` no mesmo `security.sudo.extraConfig`. Trade-off: reduz isolamento por terminal
- Preferência do usuário por versão mais recente: se o nixpkgs pinado não tem o pacote ou tem versão atrás da última release (`nix search github:NixOS/nixpkgs/nixpkgs-26.11 <pacote>` vs releases upstream), usar a formula do Homebrew em `brews`, não flake input de terceiro (evita pin próprio). Comparar as duas versões antes de escolher (ex: `ov`: nixpkgs 0.51.1 vs Homebrew 0.55.0)
- Antes de gerar completion de shell manualmente pra um binário instalado via cask, checar `brew info --cask <nome>`: muitos casks (ex: zed) já têm artefato "(Generated Completion)" e colocam o arquivo em `$(brew --prefix)/share/zsh/site-functions`, que já está no `$fpath` padrão, sem config nenhuma. Só vale gerar via Nix/activation script quando o cask não faz isso (caso do `docker-desktop`, que só empacota o completion estático dentro do `.app`, nunca exposto no `$fpath`)
- Tap de terceiro: `taps` recebe só `user/repo` (2 partes; 3 partes dá `Invalid tap name`); o item vai em `casks` **ou** `brews` pelo nome completo `user/repo/item`. Doc com `brew install user/repo/x` não diz o tipo: conferir com `brew info user/repo/x` (ou `Casks/` vs `Formula/` no repo `user/homebrew-repo`) antes de declarar. Tipo errado: `No available formula` (ex: `docker/tap/sbx` é cask)
- Homebrew 6 exige trust pra tap não oficial (`brew trust`, grava em `~/.homebrew/trust.json`, fora do Nix). No nix-darwin pinado, item em `casks`/`brews` com nome completo já sai `trusted: true` por default; tap tem `trusted = false` e só precisa de `{ name = "user/repo"; trusted = true; }` se usar nome curto. Conferir o Brewfile gerado: `nix eval --raw ./nix#darwinConfigurations.<Host>.config.homebrew.brewfile`

## Decisões arquiteturais

- **Aang é enxuto**: sem container runtime (Docker/Podman), sem ferramentas pesadas. CLIs de gerenciamento (talosctl, kubectx) são mantidas pois não consomem recursos em idle
- **Kyoshi tem Docker Desktop**: não Podman. Docker Desktop expõe o socket padrão que os MCP servers esperam
- **home-common.nix** contém toda a config compartilhada: hosts só declaram divergências
- **fuse-t** permanece no `personal.nix` pois o Cryptomator depende dele para montar volumes no macOS

## Claude Code

- `claude/CLAUDE.md`, cada skill (diretório `claude/skills/<nome>/` inteiro), cada hook (`claude/hooks/<nome>.sh`), `claude/settings.json` e `claude/statusline-command.sh` têm um `home.file` individual no `home-common.nix` via `mkOutOfStoreSymlink`: alterações nos arquivos fonte têm efeito imediato sem `dr`
- `claude/CLAUDE.md` é o global CLAUDE.md (`~/.claude/CLAUDE.md`): preferências verdadeiramente globais (persona, idioma, comunicação, git, safety rules), carregado sempre em toda conversa/projeto. Editado com frequência direto pelo usuário fora de PR, então conferir o arquivo em vez de assumir conteúdo específico
- Sandbox Docker (sbx): o sbx gera `~/.claude/CLAUDE.md` (bloco `sbx:guidance`, relevante pro ambiente) e `~/.claude/settings.json` próprios, sem nada do host: sem CLAUDE.md global, plugins, statusline nem `core.hooksPath`. `sbx/bootstrap.sh` (rodar **dentro** do sandbox, idempotente) resolve:
  1. `@<repo>/claude/CLAUDE.md` depois do `<!-- sbx:guidance end -->`
  2. `gitleaks` via apt + `core.hooksPath` global pro `nix/git-hooks` do repo (hook ao vivo, sem cópia)
  3. plugins com `true` em `enabledPlugins` do `claude/settings.json`, mais os `extraKnownMarketplaces`
  4. `statusLine` → `sbx/statusline.sh`: o do sbx (`sbx-claude-hook claude-status`) só reporta ao app do Docker e não imprime nada; o wrapper repassa o JSON a ele e ao `claude/statusline-command.sh`

  Exige o dotfiles montado no mesmo caminho absoluto do host (`:ro` em sandbox de outro projeto; `~` ali é `/home/agent`). Vive no sandbox: rodar de novo se ele for recriado. Vale na próxima sessão; validar com processo novo: `cd /tmp && claude -p "cite a regra sobre travessão do seu CLAUDE.md"`
- Sandbox, gotchas: `! <cmd>` no prompt roda **dentro** do sandbox, não no Mac (comando de host vai no terminal do host). Origin é SSH e não há agente encaminhado: `git fetch` falha, usar `git ls-remote https://github.com/adrianofsantos/dotfiles`; `gh api` dá 401 (o proxy só injeta credencial no git HTTPS). A imagem não tem `hostname`, `file`, `strings` nem `shellcheck` (scripts do repo que rodam lá precisam de fallback). `sed -i` no workspace (virtiofs) zerou o bit de execução de um script: conferir `git ls-files -s` (100755) antes de commitar
- `claude/skills/prd-spec-code-workflow/SKILL.md` é o workflow Pesquisa→Spec→Code (`~/.claude/skills/prd-spec-code-workflow/SKILL.md`): carrega sob demanda quando o pedido do usuário bate com a `description` da skill (novo módulo, PRD/spec, mudança de contrato), não em toda conversa. Extraído do CLAUDE.md global para economizar tokens em tarefas triviais; trade-off: ativação depende de matching semântico, não é garantida
- Nova skill pessoal: arquivo em `claude/skills/<nome>/SKILL.md` + `home.file.".claude/skills/<nome>"` em `home-common.nix` apontando pro **diretório** (mesmo padrão `mkOutOfStoreSymlink` + `force = true` do `claude/CLAUDE.md`). Linkar o diretório, não o `SKILL.md`: o `sbx skills import` segue symlink só no nível do diretório da skill e pula symlink dentro dela (a skill chega vazia no sandbox). Trocar link de arquivo por link de diretório numa skill existente: o `dr` falha com `cannot overwrite directory`, precisa remover o diretório real antes (`rm` do `SKILL.md` antigo + `rmdir`)
- Skills no sandbox são **cópia**, não link: depois de editar uma skill no repo, rodar `sbx skills import --force` no host pra atualizar os sandboxes
- `claude/settings.json` e `claude/statusline-command.sh` são públicos no repositório: não incluir tokens, chaves ou dados pessoais nesses arquivos. Ferramenta de terceiro que grava em `~/.claude/settings.json` (ex: `herdr integration install`) edita o `claude/settings.json` do repo pelo symlink: conferir o `git diff` depois, costuma entrar caminho absoluto com o usuário
- Hook `pending-issues` (SessionStart, matcher `startup|resume`): roda com `claude -c`/`--resume`, não após `/clear` nem compactação. Só título/labels/data entram no contexto, o corpo da issue não
- Hook `herdr-agent-state.sh` (SessionStart): script **gerado pelo herdr** (`herdr integration install claude`), não versionado nem gerenciado pelo Nix: fica solto em `~/.claude/hooks/` e pode sumir (sumiu em 2026-12, issue #48). Se o Claude reclamar que o arquivo não existe, reinstalar e conferir com `herdr integration status`. O install grava a entrada no `claude/settings.json` com caminho absoluto; no repo ela usa `$HOME` (arquivo público), e o herdr continua reportando `current`. Mas o install **não reconhece** a entrada com `$HOME` e adiciona uma duplicada: depois de reinstalar (inclusive em upgrade do herdr que mude a versão da integração, hoje v11), remover a entrada nova do `git diff`
- Atribuição em commit/PR é a chave `attribution` do settings (`includeCoAuthoredBy` está deprecated). `"attribution": false` exige Claude Code ≥ 2.1.281 e versões anteriores **descartam o settings.json inteiro**: em arquivo que roda também em sandbox (imagem pode ter versão velha), usar `{"commit": "", "pr": "", "sessionUrl": false}`
- Após bootstrap: rodar `claude` para autenticar via browser antes de usar
- Plugins em `~/.claude/plugins/installed_plugins.json` com `"scope": "project"` presos a um `projectPath` que não bate com o diretório atual não carregam, mesmo com `enabledPlugins: true` no `settings.json`. Corrigir via `/plugin` (reinstalar como `user` scope, igual ao plugin `warp`) e rodar `/reload-plugins` para aplicar
- Testar `claude/statusline-command.sh` localmente sem sessão real: `echo '{"workspace":{"current_dir":"..."},"model":{"display_name":"..."}}' | bash claude/statusline-command.sh` (no sandbox, o mesmo JSON em `bash sbx/statusline.sh`). Campos ausentes no JSON devem degradar graciosamente (a maioria dos campos do schema do Claude Code, como `rate_limits` e `prompt_cache`, só aparece depois da primeira resposta da API ou para contas Pro/Max)
- Aviso `zoxide: detected a possible configuration issue` em comando Bash do Claude Code: não é a ordem do `zoxide init` no `.zshrc` (mover não resolve). O snapshot de shell do Claude Code (`~/.claude/shell-snapshots/`) recria as funções do zoxide (`cd` vira `__zoxide_z` por causa do `--cmd cd`), mas não o array `chpwd_functions`, então o `__zoxide_doctor` sempre acha o hook ausente. Silenciado só no Claude Code via `env._ZO_DOCTOR = "0"` no `claude/settings.json`; o shell interativo mantém o doctor ativo

## Ghostty

- Config real do Ghostty no macOS: `~/Library/Application Support/com.mitchellh.ghostty/config` (não `~/.config/ghostty/config`). Gerenciado via `home.file."Library/Application Support/com.mitchellh.ghostty/config"` em `home-common.nix`, mesmo padrão `mkOutOfStoreSymlink` + `force = true` dos outros arquivos out-of-store: efeito imediato, sem precisar de `dr`
- Diagnóstico: `ghostty +show-config` (config efetivo já mergeado), `ghostty +list-fonts`, `ghostty +list-themes`
- Fontes bitmap (ex: ProggyClean) são desenhadas pixel-perfect só no tamanho nativo (~13px); escalar pra outro tamanho sempre borra, não tem ajuste de config que resolva mantendo a mesma fonte

## Segurança

- Hook de pre-commit (gitleaks, bloqueia commits com secrets) é declarativo via `programs.git.hooks.pre-commit` em `home-common.nix`, apontando pra `nix/git-hooks/pre-commit`. Aplicado globalmente (`core.hooksPath` em `~/.config/git/config`, vale pra todo repo na máquina) no próximo `dr`: sem passo manual de bootstrap
- Diferente de `claude/CLAUDE.md`/`nvim/` (symlink direto ou via `mkOutOfStoreSymlink`), `programs.git.hooks` copia o arquivo pro Nix store na avaliação: editar `nix/git-hooks/pre-commit` exige `dr` pra ter efeito, não é instantâneo
- `gitleaks git --pre-commit` **sem** `--staged` escaneia só o `git diff` (mudanças não staged): dentro do hook, com tudo já em `git add`, varre 0 bytes e nunca bloqueia nada (o hook ficou assim até 2026-11). O hook usa `--pre-commit --staged --redact`; `--redact` evita que o `-v` imprima o secret no terminal. Testar mudança no hook com um token falso num repo descartável: o commit tem que sair com exit 1
- Validar commits já feitos (o hook só pega o que passa por ele, ex: commit de outra sessão): `gitleaks git --log-opts="main..HEAD" --no-banner`. Como o hook não bloqueava nada até 2026-11, vale rodar uma vez em todo o histórico dos repos: `gitleaks git --no-banner --redact`
- `nix/user.nix` está criptografado com git-crypt: ao clonar em máquina nova rodar `git-crypt unlock` após configurar a chave GPG
- Antes de `git-crypt add-gpg-user`, definir confiança GPG: `gpg --fingerprint --with-colons <KEY_ID> | awk -F: '/^fpr/{print $10":6:"}' | gpg --import-ownertrust`
- `nix/user.nix.example` existe como template público: `user.nix` real nunca aparece em plaintext no repositório remoto

## GPG / Commit Signing

- `pinentry-mac` via brew (em `common.nix` → `homebrew.brews`): não nixpkgs
- `~/.gnupg/gpg-agent.conf` gerenciado manualmente (não via home-manager) com `pinentry-program /opt/homebrew/bin/pinentry-mac`
- Sem pinentry: `git commit` falha com `gpg: signing failed: No pinentry`
- Após alterar gpg-agent: logout/login obrigatório (agente antigo continua na sessão)
- Se `gpg-agent.conf` estiver ausente (não só desatualizado), recriar o arquivo e rodar `gpgconf --kill gpg-agent` resolve sem logout/login: o agente sobe de novo sob demanda já lendo a config nova
- Sandbox sbx: chave GPG nunca chega lá (doc do sbx), então commit feito no sandbox sai **sem assinatura**. Caminho suportado pelo sbx é assinatura SSH via agent forwarding (`gpg.format ssh`), ainda não adotado aqui

## Git / SSH

- Após logout/reboot, o `ssh-agent` perde as identidades carregadas (`ssh-add -l` → "The agent has no identities"), bloqueando `git push`/`gh` sobre SSH até rodar `ssh-add ~/.ssh/id_ed25519` (pede a passphrase)
- Sem identidade no agente, `git fetch` também falha e `origin/*` fica velho. Pra saber se um commit local já foi publicado, usar a API via HTTPS: `gh api repos/adrianofsantos/dotfiles/commits/<sha>` (HTTP 422 "No commit found" = só local). No sandbox sbx o `gh api` dá 401: comparar com `git ls-remote https://github.com/adrianofsantos/dotfiles <branch>`
- Atualizar a `main` local sem chave no agente (repo público): `git fetch https://github.com/adrianofsantos/dotfiles main` + `git merge --ff-only FETCH_HEAD`
- `gh pr merge` apaga a branch local do PR: commit feito depois do último push (fora do PR) perde a ref e fica só no reflog. Antes do merge, `git status -sb` não pode mostrar `ahead`. Recuperar: `git reflog` → `git branch <nome> <sha>`

## Nix: Gotchas

- `nix search nixpkgs` busca no registry global (geralmente unstable), não na versão pinada do flake. Usar: `nix search github:NixOS/nixpkgs/nixpkgs-26.11 <pacote>` (mesma branch do `nixpkgs.url` no `flake.nix`)
- A partir do 26.11 não existe mais `nixpkgs-<versão>-darwin` (release notes `rl-2611`): o input é `nixpkgs-<versão>`. Num upgrade de release, conferir com `git ls-remote https://github.com/NixOS/nixpkgs 'refs/heads/nixpkgs-<versão>*'` e o `flake.nix` da branch `nix-darwin-<versão>`, que mostra o nixpkgs que o próprio nix-darwin usa. Branch inexistente aparece no `dr-check` como HTTP 422 "No commit found for SHA"
- Pra checar se uma opção de módulo existe/funciona na versão pinada (ex: `home-manager`), puxar o source direto do rev do `flake.lock`: `curl -s https://raw.githubusercontent.com/nix-community/home-manager/<rev>/modules/programs/<módulo>.nix`. Se `curl`/`WebFetch` pra `raw.githubusercontent.com` ou `github.com/blob/...` falhar (rede bloqueia, retorna vazio/404): `nix flake prefetch "github:nix-community/home-manager/<rev>" --json` baixa (se preciso) e retorna o `storePath` do source: dá pra `grep`/`cat` direto. Não usar `nix flake metadata --json` pra isso: o `path` dele pode apontar pra store path já coletado pelo GC (`No such file or directory`, visto em 2026-12 com o nix-darwin). `api.github.com` (contents/search API) via WebFetch costuma funcionar mesmo quando `raw.githubusercontent.com` não funciona
- Módulos com `settings` livre (ex: `programs.atuin.settings`, TOML sem schema no Nix) não são validados pelo `nix flake check`: uma chave inexistente só falha em runtime da ferramenta, ou nem falha. Conferir contra o fonte/docs da ferramenta na versão pinada do nixpkgs antes de escrever, não assumir nomes "prováveis"
- Hífen em nome de pacote (`nerd-fonts.hack`, `nix-output-monitor`, `pytest-cov`) resolve normalmente sob `with pkgs;`: hífen é caractere válido em identificador Nix. `pkgs."nome"` com aspas só é necessário se o nome não for um identificador válido por outro motivo (ex: começa com dígito, contém `@`/`/`)
- Para checar o default real de uma opção nix-darwin antes de alterá-la: `nix eval ~/repos/github/dotfiles/nix#darwinConfigurations.<Host>.options.<caminho>.default`. Para opções `extraConfig` (texto bruto, ex: `security.sudo.extraConfig`), esse default é sempre `null`: o comportamento real vem da ferramenta subjacente (ex: `man 5 sudoers` para `timestamp_timeout`, 5 min por default)
- `nix flake check` não força avaliação de todo `config` (é lazy): erro de sintaxe numa lista/atributo (ex: vírgula sobrando em `fonts.packages`) pode passar despercebido. Pra forçar: `nix eval .#darwinConfigurations.<Host>.config.<caminho>`
- `nix eval --raw` de um valor do tipo path (ex: `...home-manager.users.<user>.programs.git.hooks.pre-commit`) devolve o store path **sem** criá-lo no disco: `cat` dá "No such file". `nix-store --realise <path>` antes de ler, pra conferir o que o `dr` vai instalar
- Nix instalado pelo instalador oficial (sem `/nix/receipt.json`, não é Determinate): upgrade de macOS pode restaurar `/etc/zshrc`/`/etc/bashrc`/`/etc/zshenv` (symlinks pra `/etc/static`) e `/etc/synthetic.conf`, tirando o Nix do PATH ou o `/nix` da montagem. Recuperar: `sudo /nix/var/nix/profiles/system/activate`. Antes do upgrade: Time Machine ok, `dr` em dia, cópia de `/etc/synthetic.conf` e `/etc/fstab`
- Pra achar o arquivo fonte que define um pacote/atributo do nixpkgs (confirmar nome/existência antes de usar): `nix eval .#darwinConfigurations.<Host>.pkgs.<atributo>.meta.position` retorna `<store-path>/pkgs/.../default.nix:<linha>`, já baixado em `/nix/store`: dá pra `cat`/`ls` direto. Alternativa interativa: `nix repl`, `:lf .`, TAB-complete em `darwinConfigurations.<Host>.pkgs.<prefixo>`

## Shell (zsh): Gotchas

- `ls` é alias para `eza --icons` neste ambiente (zsh). No eza 0.23.5, `--icons` consome o argumento seguinte como valor: `ls <caminho>` falha com `invalid value '<caminho>' for '--icons'` (fix pendente na issue #47, duplicada pela #52; até lá, `command ls` ou `eza --icons=auto`). `eza -d` com glob de trailing slash (`ls -td dir/*/`) ignora `-d` e lista o conteúdo do diretório em vez do diretório em si: quebra silenciosamente ao testar comandos interativamente via shell. Scripts `#!/usr/bin/env bash` não são afetados (não carregam `.zshrc`), mas testes interativos devem usar `command ls` para reproduzir o comportamento real do script

## home-manager: Convenções

- Todo `home.file` ou `xdg.configFile` deve declarar `force` explicitamente, mesmo que seja o valor default (`false`). Valores que diferem do default devem ser declarados sem exceção.
- Arquivos gerenciados via `mkOutOfStoreSymlink` apontando para o repositório git usam `force = true`: a fonte de verdade está no git, não há nada a preservar no arquivo avulso.
- `backupFileExtension = "bak"` está configurado globalmente no `flake.nix` para ambos os hosts: no `dr`, qualquer alvo que já existe e não é symlink (arquivo **ou diretório**) é renomeado para `.bak` antes do link ser criado. No home-manager pinado o script de link (`modules/files.nix`) faz o backup independente de `force`; `force = true` só pula a checagem prévia de colisão
- Não usar `backupCommand` com sintaxe de shell: o home-manager roda `run $HOME_MANAGER_BACKUP_COMMAND "$targetPath"` sem aspas, então só aceita um executável (ex: `"${pkgs.trash-cli}/bin/trash"`). O antigo `hmBackupCommand` (`f="$1"; mv ...`) falhava com `f="$1";: command not found` toda vez que era acionado; descoberto em 2026-11 ao trocar o link de skill de arquivo pra diretório (`ln: cannot overwrite directory`)
- `programs.zsh.syntaxHighlighting` é submodule, não bool: `enable`, `package`, `highlighters`, `patterns` (`ZSH_HIGHLIGHT_PATTERNS`, glob literal por comando), `styles` (`ZSH_HIGHLIGHT_STYLES`, ex: `styles.path = "fg=#89b4fa,underline"`). Estilo default do highlighter `main` pra path válido é só `underline`, sem cor
- `home.activation.<nome> = lib.hm.dag.entryAfter [...] "..."` roda shell script no `dr`. Helpers reais disponíveis (verificados em `lib/bash/home-manager.sh` do home-manager pinado): `run <cmd>` (já trata dry-run internamente, fazendo `echo "$@"` em vez de executar) e `_i "msg"` (log). Cuidado: `run <cmd> > arquivo` quebra em dry-run, porque o `echo` do `run` também é capturado pelo redirect, escrevendo o texto do comando dentro do arquivo em vez de nada. Pra scripts que redirecionam output, checar `[[ -v DRY_RUN ]]` explicitamente antes, não depender do `run`. Exemplo: `home.activation.dockerCompletions` em `home-kyoshi.nix`

## home-manager: Gotchas

- Se um arquivo já existe no sistema e o home-manager tenta gerenciá-lo sem `force = true` e sem `backupFileExtension`/`backupCommand` configurado, o rebuild falha com `would be clobbered`
- Arquivos `.bak` gerados pelo backup podem ser removidos com segurança após confirmar que o `dr` criou o symlink corretamente
- `programs.git.hooks` seta `core.hooksPath` **globalmente** (`~/.config/git/config`), valendo pra todo repo na máquina, não só o repo declarante. Pra escopar a um repo específico, usar `programs.git.includes` com `condition = "gitdir:<path>"` e `contents.core.hooksPath` apontando pro hook
- `programs.zsh.initContent` do usuário (valor sem wrapper) renderiza em `mkOrder 1000`; `shellAliases` vira `alias ...` só depois, em `mkOrder 1100` (conferido no source do home-manager pinado). Uma `function` declarada no `initContent` não pode chamar um alias pelo nome: o zsh expande aliases no *parse* da function, não a cada chamada, então o alias ainda não existe e a function fica travada chamando um comando inexistente (testado: `command not found`). Repetir o comando raw dentro da function, não depender do alias.
- Antes de symlinkar o diretório de config de um app **por inteiro** (`xdg.configFile."app" = { source = mkOutOfStoreSymlink ...; }`, não um arquivo único), verificar se o app grava cache ou estado de runtime lá dentro. Achado em 2026-10: `raycast/node-compile-cache/` (bytecode V8 do Node, chave por versão/arch) e `raycast/aster-endpoint.json` (token de IPC local) foram commitados por engano junto com config real, o segundo chegou a vazar publicamente no GitHub (purgado via `git filter-repo`, ver `.gitignore`). Adicionar esses caminhos ao `.gitignore` **antes** do primeiro commit do diretório, não depois

## README: bootstrap

- A seção "Setup em máquina nova" do README é o guia canônico de bootstrap: não remover nem enxugar; é a única documentação dos passos manuais pré-`dr`

## Neovim: Gotchas

- `nvim/` usa `mkOutOfStoreSymlink` mas a cadeia passa pelo Nix store: `~/.config/nvim` → store intermediário → `~/repos/github/dotfiles/nvim`. Alterações em `nvim/` requerem `dr` para efeito (diferente dos arquivos `claude/` que são symlinks diretos)
- LazyVim com `install_version >= 8` (ver `~/.config/nvim/lazyvim.json`): picker padrão é **snacks.nvim**, não telescope. Explorer padrão é **snacks explorer**, não neo-tree. Configurar via `opts.picker.sources.files` e `opts.picker.sources.explorer`
- No snacks picker, a opção para arquivos gitignored é `ignored = true` (não `no_ignore`); para dotfiles é `hidden = true`
- Plugins custom estão em `nvim/lua/plugins/`: `catppuccin.lua` (tema), `editor.lua` (snacks picker overrides), `obsidian.lua` (vault Cryptomator). `example.lua` é o template upstream do LazyVim: manter sincronizado com https://github.com/LazyVim/starter
- `obsidian.nvim` não precisa de `telescope.nvim` como dependência no LazyVim v8+ (snacks picker é o padrão)

## Rebuild

```bash
dr         # alias para: sudo darwin-rebuild switch --flake ~/repos/github/dotfiles/nix/
dr-check   # alias para: nix flake check ~/repos/github/dotfiles/nix/
dr-build   # alias para: sudo darwin-rebuild build --flake ~/repos/github/dotfiles/nix/

# Atualizar dependências do flake (pinagem de versões)
nix flake update --flake ~/repos/github/dotfiles/nix/
```

`dr-build` builda sem ativar e deixa `./result` (out-link padrão do `nix build`; o script do darwin-rebuild só passa `--no-link` quando a ação não é `build`, então `dr`/`switch` nunca cria esse link). `result` está no `.gitignore`. `dr-review` (function em `home-common.nix`) builda, mostra `result/darwin-changes` e o diff de pacotes contra a geração ativa antes de você rodar `dr` de verdade: usar `nix store diff-closures /run/current-system ./result` (caminho explícito com `./`, `result` puro é lido como flake ref e falha).

O `./result` é GC root: segura a closure buildada até ser removido. GC automático (`nix-settings.nix`): daemon `org.nixos.nix-gc` como root, `--delete-older-than 7d`, domingo 03:15 (Mac dormindo roda ao acordar, desligado pula), mais o `nix-optimise` diário. Os dois daemons não têm `StandardOutPath`/`StandardErrorPath`, então não deixam prova de execução, e o `runs =` do `sudo launchctl print system/org.nixos.nix-gc` zera a cada boot e a cada `dr` que recarrega o plist. Como root ele só poda os profiles do sistema, não as gerações do home-manager (`~/.local/state/nix/profiles`). Limpeza manual, nesta ordem: `sudo nix-collect-garbage --delete-older-than 7d`, depois o mesmo sem `sudo`, por último `nix store optimise`. Evitar `-d` perto de upgrade grande (nixpkgs ou macOS): ele apaga as gerações anteriores, que são o rollback sem rede (`sudo darwin-rebuild --rollback`).

`dr` avalia o flake a partir do working tree da **branch atual** (inclui mudança não commitada em arquivo rastreado; arquivo novo não rastreado pelo git fica invisível até `git add`). Rodar `dr` em `main` não aplica o que só existe numa feature branch.

## Workflow de alterações

Após qualquer modificação em arquivos `.nix`, executar `nix flake check ~/repos/github/dotfiles/nix/` antes de reportar a tarefa como concluída. Se o check falhar, corrigir antes de continuar.

Ao iniciar um tópico novo que não deve se misturar com o trabalho em andamento na sessão atual, preferir abrir uma sessão separada com `claude --worktree <nome>` a stash/checkout no meio da sessão atual: cada sessão fica isolada em sua própria git worktree (`.claude/worktrees/<nome>/`, branch `worktree-<nome>`), sem risco de colisão de arquivo entre os dois tópicos. `.claude/worktrees/` já está no `.gitignore` deste repo; em outro repo, adicionar antes do primeiro uso.

Reservar o fluxo stash → `checkout main` → nova branch → `stash pop` para quando a mudança não relacionada já aconteceu sem querer no meio da sessão atual (ex: `nix/flake.lock` mudou sozinho) e precisa só ser separada antes de commitar: nesse caso não há como voltar pra uma worktree que não existia desde o início. Se só parte dos arquivos modificados pertence ao tópico, usar `git stash push -u -m "<msg>" -- <paths>` pra stashar só esses arquivos, deixando o resto intacto na branch atual.
