{
  config,
  lib,
  pkgs,
  ...
}:
let
  completions = import ../../../packages/zsh-completions.nix { inherit pkgs; };
  mise = config.programs.mise;
  # The condition under which the Home Manager module writes globalConfig to
  # mise/config.toml.
  miseManagesGlobal = mise.enable && !mise.mutableSettings && mise.globalConfig != { };
  miseGlobalConfig = "${config.xdg.configHome}/mise/config.toml";
in
{
  home.sessionVariables.NODE_USE_SYSTEM_CA = "1";
  home.sessionPath = lib.mkBefore [ "${config.home.homeDirectory}/.local/bin" ];
  programs.bash = {
    enable = true;
    enableCompletion = true;
  };
  programs.zsh = {
    enable = true;
    dotDir = "${config.xdg.configHome}/zsh";
    enableCompletion = false;

    prezto = {
      enable = true;
      package = import ../../../packages/prezto.nix { inherit pkgs; };
      editor.keymap = "emacs";
      prompt.theme = "sorin";
      extraConfig = ''
        typeset -a _dotfiles_modules
        zstyle -a ':prezto:load' pmodule _dotfiles_modules
        (( $+commands[git] )) || _dotfiles_modules=(''${_dotfiles_modules:#git})
        (( $+commands[brew] )) || _dotfiles_modules=(''${_dotfiles_modules:#homebrew})
        if (( $+commands[gpg-agent] )) \
            && ! grep -Eq '^[[:space:]]*enable-ssh-support([[:space:]]|$)' "''${GNUPGHOME:-$HOME/.gnupg}/gpg-agent.conf" 2>/dev/null \
            && ! grep -Eq 'SSH_AUTH_SOCK|SSH_AGENT_PID' "''${XDG_CACHE_HOME:-$HOME/.cache}/prezto/gpg-agent.env" 2>/dev/null; then
          _dotfiles_modules=($_dotfiles_modules[1,-6] gpg $_dotfiles_modules[-5,-1])
        fi
        zstyle ':prezto:load' pmodule $_dotfiles_modules
        unset _dotfiles_modules
      '';
      pmodules = [
        "environment"
        "terminal"
        "editor"
        "history"
        "directory"
        "spectrum"
        "utility"
        "git"
      ]
      ++ lib.optional (config.my.kind == "darwin") "homebrew"
      ++ [
        "completion"
        "syntax-highlighting"
        "history-substring-search"
        "autosuggestions"
        "prompt"
      ];
    };

    shellAliases = {
      nrs = "nr switch";
      nrd = "nr build";
    }
    # boot and test need a bootloader generation, which only NixOS has; the
    # non-NixOS nr refuses them.
    // lib.optionalAttrs (config.my.kind == "nixos") {
      nrb = "nr boot";
      nrt = "nr test";
    };

    history = {
      size = 10000;
      save = 10000;
      path = "$HOME/.local/state/zsh/history";
      extended = true;
      ignoreDups = true;
      ignoreAllDups = true;
      saveNoDups = true;
      findNoDups = true;
      expireDuplicatesFirst = true;
      share = true;
    };

    initContent = lib.mkBefore ''
      typeset -U path
      path=("$HOME/.local/bin" $path)
      export PATH
      # Keep the user's local completion functions ahead of system functions.
      typeset -U fpath
      fpath=(${completions}/share/zsh/site-functions $HOME/.local/share/zsh/site-functions(N) $fpath)
      [[ -z $TTY ]] || export GPG_TTY=$TTY

    '';
  };

  programs.mise = {
    enable = true;
    # Track upstream releases instead of nixpkgs' lagging version.
    package = import ../../../packages/mise.nix { inherit pkgs; };
    enableZshIntegration = true;
    globalConfig.settings = {
      # mise compiles runtimes from source by default on NixOS; nix-ld runs the
      # precompiled binaries instead.
      all_compile = false;
    }
    // lib.optionalAttrs (config.my.kind != "darwin") {
      # mise installs upstream rustup, whose toolchains link without an rpath to
      # Nix libraries such as OpenSSL. The Nix rustup patches their linker.
      # Projects pin a version in rust-toolchain.toml; mise.toml pins are ignored.
      disable_tools = [ "rust" ];
    };
  };

  # A writable config.toml would collide with the store link. The force
  # mirrors the module's own condition, because a force on an entry the
  # module does not declare leaves it with no source.
  xdg.configFile = lib.mkIf miseManagesGlobal { "mise/config.toml".force = true; };
}
