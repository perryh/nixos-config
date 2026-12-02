# Shared user/home config (home-manager) — identical on every host.
# Host-specific user tweaks belong in hosts/<name>.nix under
# home-manager.users.perryh = { ... }.
{ pkgs, unstablePkgs, llmAgentsPkgs, ... }: {
  home.stateVersion = "26.05";

  home.packages = (with pkgs; [
    ripgrep
    fzf
    eza
  ]) ++ [
    # OpenCode 2 desktop GUI client — per-user next to the opencode CLI
    # (programs.opencode below), from the SAME llm-agents.nix rev, so the GUI
    # and CLI are always the same version. It is a GUI app, so it does not
    # live in a system group (those are Linux-only on the Mac); llm-agents
    # ships both a linux .deb repack and a darwin .dmg, so this covers every
    # machine.
    llmAgentsPkgs.opencode2-desktop
    # llm-agents installs the OpenCode 2 CLI as `opencode2` on purpose (so it
    # can coexist with v1's `opencode`). Keep the old command name as a
    # symlink so scripts, shell history and PATH lookups by the desktop app
    # keep working; the wrapper in opencode2 still supplies ripgrep on PATH.
    (pkgs.runCommand "opencode-2-compat" { } ''
      mkdir -p $out/bin
      ln -s ${llmAgentsPkgs.opencode2}/bin/opencode2 $out/bin/opencode
    '')
    # dsh — DeepSeek's terminal agent harness. This repo used to build it
    # locally from the published npm tarball (npmDepsHash + the
    # --expose-internals / /bin/bash fixes in its postInstall); llm-agents.nix
    # now ships the same build, so take it from the SAME flake rev as
    # opencode2 (nix flake update llm-agents). Dev version by design: upstream
    # tracks the npm `next` dist-tag. Terminal-only, so per-user like omp.
    llmAgentsPkgs.dsh
    # pi (pi-coding-agent) — another terminal coding agent, from the same
    # llm-agents pin. llm-agents compiles it with Bun into a standalone binary
    # (upstream's release layout, theme/assets/native prebuilds included) and
    # wraps it with fd + ripgrep on PATH. The npm/Node entry point is only
    # used there when Bun is turned off. Terminal-only, so per-user.
    llmAgentsPkgs.pi
    # Expo Application Services CLI (eas build/submit/update). The stable
    # 26.05 pin is far behind (18.7.0 there vs 27.2.0 on unstable), so it
    # rides the nixpkgs-unstable pin. It is a plain Node CLI (no GUI), so
    # per-user home.packages keeps one version on the NixOS hosts and the Mac
    # alike.
    unstablePkgs.eas-cli
  ];
  # OMP coding agent (omp.sh). Installed per-user from the nixpkgs-unstable
  # pin; the upstream home-manager module owns the config. (llm-agents.nix
  # also carries an `omp` package — deliberately not used: the official flake
  # + nixpkgs build is what this repo tracks.) On every switch the
  # declared settings are installed to ~/.omp/agent/config.yml as a writable
  # copy (omp locks + rewrites the file at runtime), so runtime changes made
  # inside omp (/settings) are overwritten by these values next switch.
  # Migrated verbatim from the live config.yml on 2026-09-18.
  programs.omp = {
    enable = true;
    package = unstablePkgs.omp;
    settings = {
      modelRoles.default = "ggpc/qwen3.8-27b:high";
      providers.webSearchOrder = [
        "zai" "perplexity" "gemini" "anthropic" "codex" "xai" "exa"
        "tinyfish" "jina" "kagi" "tavily" "firecrawl" "brave" "kimi"
        "parallel" "synthetic" "searxng" "startpage" "duckduckgo"
        "ecosia" "google" "mojeek" "public"
      ];
      providers.memoryModel = "online";
      providers.imageOrder = [ "xai" ];
      setupVersion = 2;
      theme.dark = "amethyst";
      symbolPreset = "unicode";
      display.showTokenUsage = true;
      display.showTurnTime = true;
      memory.backend = "mnemopi";
      autolearn.enabled = true;
      autolearn.autoContinue = true;
      readLineNumbers = true;
      read.renderMarkdown = true;
      bash.enabled = true;
      astGrep.enabled = true;
      generate_image.enabled = true;
      checkpoint.enabled = true;
      github.enabled = true;
      security.enabled = true;
      computer.enabled = true;
      commands.enableOpencodeUser = true;
      browser.headless = true;
      composer.tokenRate = true; # show streaming tok/s at the composer
      display.cacheMissMarker = true; # flag assistant turns that missed the prompt cache
    };
  };

  # OpenCode 2 CLI (opencode.ai), prebuilt by llm-agents.nix from the
  # published Bun executable. Installed per-user here (not in a system group,
  # which is Linux-only) so the Mac gets it too. The version is whatever the
  # `llm-agents` flake input pins (nix flake update llm-agents); nixpkgs no
  # longer provides it. The binary is `opencode2`, with `opencode` kept as a
  # compat symlink above.
  # No settings here on purpose: the module writes ~/.config/opencode/
  # opencode.json + tui.json only when programs.opencode.settings/tui are set,
  # and this machine's opencode.json is hand-written (plugins, providers, TUI
  # session script).
  programs.opencode = {
    enable = true;
    package = llmAgentsPkgs.opencode2;
  };

  # nixpkgs' opencode wrapper used to set this; llm-agents' does not, and the
  # store path is read-only, so keep the binary from trying to self-update.
  # home-manager exports sessionVariables to the systemd user session
  # (environment.d), so GUI launches see it too.
  home.sessionVariables.OPENCODE_DISABLE_AUTOUPDATE = "true";

  # Custom OMP models live in models.yml, separately from config.yml.
  home.file.".omp/agent/models.yml".source =
    (pkgs.formats.yaml { }).generate "omp-models.yml" {
      providers.ggpc = {
        baseUrl = "http://ggpc:8080/v1";
        api = "openai-completions";
        auth = "none";
        models = [
          {
            id = "qwen3.8-27b";
            name = "Qwen 3.8 27B (GGPC)";
            reasoning = true;
            input = [ "text" ];
            supportsTools = true;
            contextWindow = 262144;
            maxTokens = 16384;
            compat = {
              supportsToolChoice = true;
              supportsForcedToolChoice = false;
            };
          }
        ];
      };
    };

  programs.zsh = {
    enable = true;
    setOptions = [ "histignoredups" ];
    oh-my-zsh = {
      enable = true;
      theme = "robbyrussell";
      plugins = [ "git" "sudo" "z" "extract" ];
    };
    initContent = ''
      export EDITOR=nvim
    '';
  };

  programs.git = {
    enable = true;
    # Same build as the `dev` group (git lives there), which BOTH hosts track
    # from nixpkgs-unstable. On the Mac the group and this module land in the
    # same home-manager buildEnv, so mixing the stable pin's git (2.54.0) with
    # unstable's (2.56.0) fails with "two given paths contain a conflicting
    # subpath: .../bin/git-jump". Keeping one source also means `git --version`
    # matches on every machine. If `dev` ever goes back to the stable set,
    # change this (and the Mac's cliUnstableGroups) together.
    package = unstablePkgs.git;
    # home-manager manages ~/.config/git/config (a symlink into the store),
    # so `git config --global` can't write it — declare identity here instead.
    # Shared, so every machine commits with the same identity.
    settings = {
      user.name = "Perry Huang";
      user.email = "perry.huang@gmail.com";
      init.defaultBranch = "main";
    };
  };
}
