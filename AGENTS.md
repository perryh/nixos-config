# nixos-config

Multi-host NixOS flake config (public: `perryh/nixos-config`, branch `main`).
All hosts share `common/` so package versions stay identical machine to
machine; per-host files hold hostname + hardware. Configured hosts: `perry-eb`
(laptop, tailscale 100.90.212.18 — this repo is checked out at
`~/git/nixos-config` there) and `perry-office` (desktop, RTX 3060 nvidia). A
Mac is covered by a standalone home-manager configuration, `perry-mac`
(aarch64-darwin, no NixOS host), which reuses `common/home.nix` verbatim and
installs the non-GUI package groups via `home.packages` (see Mac below).
No CI, no test suite, no linter — nix parse/eval is the check.

## Layout
- `flake.nix` — pins nixpkgs `nixos-26.05`, home-manager `release-26.05`
  (follows the nixpkgs input), the `omp` flake (module only — see
  `common/home.nix`), and `nixpkgs-unstable` (rolling branch, used ONLY for
  `perry.unstableGroups` — never for the OS). `mkHost "<name>"` wires common +
  host + hardware and passes `unstablePkgs` (unstable + `allowUnfree`) through
  `specialArgs`. `homeConfigurations.perry-mac` is
  the darwin entry point, with its own darwin pkgs imports + home-manager CLI,
  and its own group selection (see Mac below).
- `common/common.nix` — shared users, services, desktop stack (Plasma 6/sddm),
  home-manager wiring, and the `perry.systemGroups` / `perry.unstableGroups`
  options. Wires the group-keyed side effects: `containers` → docker daemon +
  docker group, `browsers` → firefox module (package follows the group's
  source), `backup` → `services.restic.backups`.
- `common/pkg-groups.nix` — the named groups. Headless-safe: `core`
  (gh/neovim/vim/curl/jq), `dev`, `net`, `langs`, `containers`,
  `tools`, `backup`. Desktop-only: `browsers`, `graphics`, `media`, `office`,
  `dev-gui`, `remote`, `terminals`, `chat`. `environment.systemPackages` is
  built entirely from groups — never list bare packages there (the only
  non-group user packages today are `users.users.perryh.packages`). Hosts take
  whole groups from `nixpkgs-unstable` via `perry.unstableGroups`
  (default `[]`); such a group is removed from the stable set and installed
  from unstable exactly once.
- `common/home.nix` — shared home-manager user config: git identity, zsh +
  oh-my-zsh, `programs.omp` settings, `programs.opencode` (binary only, from
  the `llm-agents` flake input), the custom GGPC provider rendered
  into `~/.omp/agent/models.yml` by `home.file`, and the per-user
  `llmAgentsPkgs.opencode2-desktop` + `llmAgentsPkgs.dsh` +
  `llmAgentsPkgs.pi` + `unstablePkgs.eas-cli`.
- omp (oh-my-pi, omp.sh) is NOT a package group: it is installed per-user via
  home-manager — `programs.omp` in `common/home.nix`, package from
  `nixpkgs-unstable`, module from the `omp` flake input. (llm-agents.nix also
  carries an `omp` package; it is deliberately unused.) `programs.omp.settings`
  overwrite `~/.omp/agent/config.yml` (as a writable copy) on every switch,
  so edits made inside omp are lost on the next switch — same for
  `models.yml`; change settings in `common/home.nix` instead.
- OpenCode 2 (opencode.ai) comes from the `llm-agents` flake input
  (`github:numtide/llm-agents.nix`), NOT from nixpkgs: `programs.opencode`
  takes `llmAgentsPkgs.opencode2` (prebuilt Bun binary from
  `@opencode/cli-<platform>`) and the GUI is `llmAgentsPkgs.opencode2-desktop`
  (linux `.deb` repack, darwin `.dmg`). Both share one flake rev, so CLI and
  desktop are always the same version (2.4.3 at the current lock; refresh
  with `nix flake update llm-agents`). The input keeps its OWN pinned
  nixpkgs — do NOT add `inputs.nixpkgs.follows`: upstream builds/tests only
  against its own unstable pin and its README warns a stable branch breaks it.
  Paths: `llmAgentsPkgs` is passed to `common/home.nix` as a home-manager
  `extraSpecialArgs` entry — set in `mkHost` (flake.nix) →
  `common/common.nix` for the hosts, and directly in
  `homeConfigurations.perry-mac` (system `aarch64-darwin`). llm-agents names
  the binary `opencode2` on purpose (coexistence with v1), so
  `common/home.nix` also installs an `opencode-2-compat` symlink
  (`$out/bin/opencode -> .../bin/opencode2`) to keep the familiar command, and
  sets `home.sessionVariables.OPENCODE_DISABLE_AUTOUPDATE = "true"` (llm-agents'
  wrapper does not; the store path is read-only). No
  `programs.opencode.settings`: the module only writes `~/.config/opencode/
  opencode.json` + `tui.json` when those options are set, and this machine's
  files are hand-written. It is a GUI app, so the desktop stays out of the
  system groups.
- dsh (DeepSeek's terminal agent harness) comes from the `llm-agents` flake
  input too: plain `llmAgentsPkgs.dsh` in `home.packages` (same rev as
  opencode2; refresh with `nix flake update llm-agents`). It is a dev-track
  package (`@deepseek-ai/dsh` npm `next` tag), terminal-only, so per-user on
  every machine. It was formerly the repo's only local `pkgs/` build; the
  wrapper fixes that local build needed (`--expose-internals`, `/bin/bash`
  substitution) live in llm-agents now.
- pi (pi-coding-agent) is the same story: `llmAgentsPkgs.pi` from the same
  `llm-agents` pin, per-user in `home.packages`. llm-agents compiles it with
  Bun into a standalone binary laid out like upstream's release (theme,
  assets, native prebuilds) and wraps it with `fd` + `ripgrep` on PATH; it is
  terminal-only, so it stays out of the system groups. `pi-acp` (ACP adapter)
  and `picoclaw` also exist in that flake if ever needed.
- `pkgs/` — no longer exists: `dsh` (a `buildNpmPackage` from the published
  npm tarball) was the only repo-local package, and it is now taken from
  llm-agents instead, so there are no repo-local overlays in either pkgs set.
  To reintroduce one: put it at
  `pkgs/<name>/default.nix`, apply it to BOTH pkgs sets — stable via
  `nixpkgs.overlays` in common.nix, unstable via `overlays` in the flake.nix
  `unstablePkgs` import — then reference it by name in a group.
- `hosts/<name>.nix` — per-host: hostname, `perry.unstableGroups`, loader,
  NFS mounts, laptop/desktop specifics (perry-office overrides the nvidia
  driver package).
- `hosts/<name>-hardware.nix` — generated disk/luks layout; never hand-edit.
- `hosts/<name>.restic-backup.local.nix` — optional and gitignored
  (`*.local.nix`): an attrset of restic entries, imported only when the
  `backup` group is on. Each entry needs exactly one of
  `repository`/`repositoryFile`/`environmentFile` plus `passwordFile`.
  Secrets never enter the repo.

## Mac (perry-mac — home-manager only, no NixOS system)
- `perry.systemGroups` / `environment.systemPackages` do not exist there, and
  no NixOS side effect applies (no docker daemon, no firefox module, no restic
  service). CLI tools therefore come from `home.packages`.
- The Mac picks its groups the way a NixOS host does — but in the
  `homeConfigurations.perry-mac` module in `flake.nix`, via `cliGroups`
  (taken from the stable set) + `cliUnstableGroups` (unstable set). Both are
  expanded from the SAME `common/pkg-groups.nix` definitions, so no list is
  duplicated. Today: `core dev net tools backup` (stable) + `langs`
  (unstable). Each group keeps the source the NixOS hosts take it from, so
  versions stay identical machine to machine. Add a group name to those two
  lists to change what the Mac gets (GUI groups stay Linux-only).
- `lib.meta.availableOn pkgs.stdenv.hostPlatform` drops the members nixpkgs
  marks Linux-only (`iputils`, `ethtool`, `parted`, `udisks`) instead of a
  hand-kept darwin subset — verified against the locked pin. Excluded on
  purpose: `containers` (no docker daemon on darwin).
  The Mac's pkgs imports therefore need no repo-local overlay.
- Both darwin pkgs sets (`pkgs` and `unstablePkgs`) set
  `config.allowUnfree = true`, matching the NixOS side, so an unfree member
  of an enabled group (e.g. `ookla-speedtest`, or `brave` if `browsers` were
  ever enabled) evaluates on the Mac too; only `lib.meta.availableOn` prunes
  Linux-only packages.
- Deploy: `home-manager switch --flake ~/git/nixos-config#perry-mac`.
- Verify from either Linux host (darwin configs evaluate fine there; they
  just can't build): `nix eval
  .#homeConfigurations.perry-mac.config.home.packages --apply 'p: builtins.length (builtins.filter (x: x ? pname) p)'`,
  whole generation: `nix eval --raw
  .#homeConfigurations.perry-mac.activationPackage.drvPath`.

## Commands (verified)
- Deploy on the host: `sudo nixos-rebuild switch --flake ~/git/nixos-config#perry-eb`
  (`#perry-office` for the desktop).
- Mac: `home-manager switch --flake ~/git/nixos-config#perry-mac` (the CLI
  itself is installed into the profile by that config).
- Upgrade nixpkgs: `nix flake lock --update-input nixpkgs`, then rebuild all
  hosts and commit `flake.lock` (the lock file is the version pin). Refresh
  unstable-tracked groups: `nix flake update nixpkgs-unstable`; the omp module
  pin separately: `nix flake update omp`; OpenCode 2 (CLI + desktop together)
  with `nix flake update llm-agents`.
- Syntax gate (cheap — always run): `nix-instantiate --parse <file.nix>`
- Eval check (the real gate — parse catches syntax only; eval catches type
  errors and wrong attr names):
  `nix eval .#nixosConfigurations.<host>.config.environment.systemPackages --apply 'p: builtins.length (builtins.filter (x: x ? pname) p)'`
  The lambda must FORCE the elements: `--apply 'p: builtins.length p'` and
  `--apply 'p: 1'` both report success when an entry is not a `package`
  (verified against the locked 26.05 lib). Group side effects, e.g.
  `nix eval .#nixosConfigurations.<host>.config.services.restic.backups`.
  Single version: `nix eval .#nixosConfigurations.<host>.pkgs.<app>.version`
- Hardware changed: `sudo nixos-generate-config`, then
  `cp /etc/nixos/hardware-configuration.nix hosts/<name>-hardware.nix`
- Skills hold the detailed recipes: `nixos-config-pkg-verify` and
  `nixos-config-group-verify` (26.05 attr-name traps, attr-vs-`pname` names,
  forcing each element).

## Conventions
- Shared packages go into a group in `common/pkg-groups.nix` —
  `environment.systemPackages` holds only the group expansion (no bare
  packages). Side effects tie to groups: `containers` → docker daemon +
  docker group; `browsers` → firefox module; `backup` → restic service.
- `perry.unstableGroups` (same group names) takes groups from the rolling
  `nixpkgs-unstable` input (pinned in `flake.lock`); they're removed from the
  stable set and installed exactly once. Both hosts currently track
  `[ "terminals" "chat" "langs" "dev-gui" "remote" "dev" ]`.
- `browsers` stays on the stable pin on purpose: Brave's bundled Qt shim
  (theme/file dialogs) resolves platform plugins through the session's
  `QT_PLUGIN_PATH`, so it must link the same Qt as Plasma. Unstable's Brave
  links Qt 6.12 while 26.05's Plasma exports Qt 6.11 plugins, and the shim
  aborts at startup ("Could not load the Qt platform plugin"). Only move
  `browsers` back to unstable once both Qts match again.
- Headless hosts set `perry.systemGroups = [ "core" "dev" "containers" ]`
  (default = all groups; `core` = gh/neovim/vim/curl/jq).
- New host: copy `hosts/perry-eb*.nix` to the new name, add
  `nixosConfigurations."<name>" = mkHost "<name>";` (name quoted) in flake.nix.
- Any module defining top-level `options` (like common.nix) must put every
  config attr under an explicit `config = { ... }`.
- Prebuilt binaries in `pkgs/` (if reintroduced): `fetchurl` + `mkDerivation`
  with the SRI hash
  per system (base64 of the raw sha256 bytes; `nix store prefetch-file` hashes
  any URL from any machine, so darwin hashes are checkable on Linux). A bare
  static executable needs no more; a glibc-dynamic one needs
  `patchelf --set-interpreter/--set-rpath` to the nix loader (NixOS has no
  `/lib64/ld-linux-*.so.2`). Never `runCommand` a binary you must patch — and
  never run a fetched bun/bundled executable through the loader by hand
  instead: such a CLI re-executes itself, so the child execvp's the unpached
  file and dies with "error while loading shared libraries".
- `perryh`'s `openssh.authorizedKeys` mirror `github.com/perryh.keys` — keep
  in sync when keys change there.
- Secrets only in gitignored `*.local.nix` / `local/` (the repo is public).
- Commits: imperative, short, optional `scope:` prefix
  (e.g. `chat: add slack`, `media: add yt-dlp`). Git identity comes from
  home-manager's git config — don't pass `-c user.name/-c user.email`.

## Pitfalls
- Verify module options against the locked rev in `flake.lock`, not branch
  tip; module paths get reorganized between releases.
- 26.05 renames that hard-error: `users.*.initialHashedPassword` (not
  `initialHash`), `hardware.bluetooth` (not `services.bluetooth`),
  home-manager `programs.zsh.setOptions` (not `shellOptions`),
  `programs.git.settings` (not `userName/userEmail`); `gitAndTools` removed
  (plain `git`).
- `dockerTools` is a helper attrset, not a package — adding it to
  `environment.systemPackages` fails with "not of type `package`".
- `langs` carries **clang only**, on purpose: gcc-wrapper and clang-wrapper
  both ship `bin/cc` + `bin/c++`, which NixOS hides (`system-path` sets
  `ignoreCollisions`) but home-manager's `pkgs.buildEnv` profile rejects
  (exit 25, "two given paths contain a conflicting subpath") — that is what
  broke `home-manager switch` on perry-mac. Don't add gcc back; scripts/
  Makefiles that hardcode `gcc` need `CC=clang CXX=clang++` (clang still
  compiles C++ against libstdc++ by default).
- home-manager symlinks `~/.config/*` into the read-only store — manual writes
  (e.g. `git config --global`) fail EROFS; set the value in home.nix, rebuild.
- Passwords never in the repo (it is public): `users.mutableUsers` (default)
  keeps local passwords; brand-new users need `hashedPassword`.
- First full-closure build (Plasma + browsers + office) is very long — don't
  re-run on an apparent stall.
- perry-office overrides `hardware.nvidia.package` with a `mkDriver` 595.99.02
  point release (stable 26.05's driver predates kernel 7.2); drop the override
  once 26.05 ships >= 595.99.02.
- OpenCode 2 no longer comes from nixpkgs (since the 2026-12-01 switch to
  llm-agents.nix): the historical `opencode-node_modules` FOD-hash pitfall and
  its `let`-override workaround are gone with it — edit `flake.lock`
  (`nix flake update llm-agents`) instead. If it is ever moved back to
  nixpkgs, the old note (per-platform `outputHash`, "hash mismatch ...
  specified: xfOVcw1…") is in git history.
- dsh moved the same way: its local `buildNpmPackage` (npmDepsHash,
  `--expose-internals` node wrapper, `/bin/bash` substitution) is gone;
  `llmAgentsPkgs.dsh` is the same build from the `llm-agents` pin. Do not
  reintroduce a local copy — bump `flake.lock` instead.
- "Git tree is dirty" warning after a rebuild is harmless (uncommitted
  flake.lock). `flake.lock` may end up root-owned after sudo rebuilds —
  regenerate in a `cp -r` of the repo under /tmp, then swap the file back.
- Sudo rebuilds can leave root-owned files in `.git` too (e.g.
  `.git/objects/<2-hex>`), after which git fails with "insufficient permission
  for adding an object to repository database". Without sudo, fix by renaming
  the root-owned dir in place (`mv .git/objects/XX .git/objects/XX-root-owned`)
  — a same-filesystem rename needs write permission only on the parent.
- Remote work on the host: no passwordless sudo over SSH (rebuild on the
  laptop), python3 may be absent (keep one-liners pure nix), and avoid
  nix `${...}` interpolation in commands sent over ssh (the remote shell
  expands it first).
- Evals are memory-hungry here (a broad one has been killed): keep `nix eval`
  to a single attribute, and to check whether an attr exists at a pinned rev,
  probe that rev's nixpkgs source (the `fetchTarball`/store-path trick) rather
  than evaluating a whole host or home configuration.
