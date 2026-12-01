{
  config,
  lib,
  pkgs,
  ...
}: let
  emc = "${config.home.homeDirectory}/.local/bin/emc";
  motion = import ./motion-keys.nix {inherit lib;};
in {
  programs.fish = {
    enable = true;
    package = pkgs.fish;
    generateCompletions = true;
    interactiveShellInit = ''
      set --global fish_greeting
      fish_vi_key_bindings
      # bat without its pager as cat. Interactive shells only, so scripts keep the real cat.
      alias cat 'bat --paging=never'
      # Motion keys shared with Emacs and pi: dotfiles/motion/keys.json.
      ${motion.fishBinds}
    '';
    shellInitLast = ''
      if test "$INSIDE_EMACS" = vterm; and set --query EMACS_VTERM_PATH
        set --local vterm_fish "$EMACS_VTERM_PATH/etc/emacs-vterm.fish"
        if test -r "$vterm_fish"
          source "$vterm_fish"
        end
      end
    '';
    functions = {
      __motion_paragraph_target = {
        description = "Cursor offset after a paragraph motion over a text (used by the paragraph keys)";
        body = ''
          # Cursor offset (0-based) after a paragraph motion over TEXT from CURSOR.  A
          # paragraph ends at a blank line, as in Vim: forward goes to the next blank line
          # after the cursor, or to the end; backward goes to the previous blank line before
          # the cursor, or to the start.
          function __motion_paragraph_target --argument-names direction text cursor
              set -l n (string length -- $text)
              set -l newlines
              for hit in (string match -r -a -n -- '\n' $text)
                  set -a newlines (string split -- ' ' $hit)[1]
              end
              # A line is blank when it is empty: the first line when the text starts with a
              # newline (or is empty), and each line after a newline that is followed by
              # another newline or by the end of the text.
              set -l blanks
              if test $n -eq 0; or contains -- 1 $newlines
                  set -a blanks 1
              end
              for j in $newlines
                  set -l s (math $j + 1)
                  if test $s -gt $n; or contains -- $s $newlines
                      set -a blanks $s
                  end
              end
              set -l p (math $cursor + 1)
              if test "$direction" = forward
                  for s in $blanks
                      if test $s -gt $p
                          echo (math $s - 1)
                          return 0
                      end
                  end
                  echo $n
              else
                  set -l found 0
                  for s in $blanks
                      if test $s -lt $p
                          set found (math $s - 1)
                      end
                  end
                  echo $found
              end
          end
        '';
      };
      __motion_paragraph_forward = {
        description = "Move the command line cursor to the next blank line";
        body = ''
          commandline -C (__motion_paragraph_target forward (commandline | string collect) (commandline -C))
        '';
      };
      __motion_paragraph_backward = {
        description = "Move the command line cursor to the previous blank line";
        body = ''
          commandline -C (__motion_paragraph_target backward (commandline | string collect) (commandline -C))
        '';
      };
      ssh = {
        description = "OpenSSH client with a POSIX SHELL for the remote session";
        wraps = "ssh";
        body = ''
          set --local --export SHELL ${pkgs.runtimeShell}
          command ssh $argv
        '';
      };

      # Antigravity CLI through the loopback listener on 127.0.0.1:20174 (mihomo base.nix),
      # which routes to vless-sg via vless-hk. Only this command gets the proxy variables.
      agy = {
        description = "Antigravity CLI through the mihomo Singapore listener";
        wraps = "agy";
        body = ''
          set --local --export HTTPS_PROXY http://127.0.0.1:20174
          set --local --export HTTP_PROXY http://127.0.0.1:20174
          command agy $argv
        '';
      };

      # Win+; and Win+' (dotfiles/niri/config.kdl) run these through fish, since niri
      # spawns argv directly. Each opens a new GUI frame and returns at once.
      # emc/open-calc waits 0.3 s for a brand-new frame to settle; emc/open-mail
      # shows mu4e at once and falls back to the whole window if the frame refuses
      # to split (both in modules/core/emc.el).
      calc = {
        description = "Open Emacs calc in a new GUI frame";
        body = ''
          ${emc} --create-frame --no-wait --eval '(emc/open-calc)'
        '';
      };
      email = {
        description = "Open Emacs mu4e mail in a new GUI frame";
        body = ''
          ${emc} --create-frame --no-wait --eval '(emc/open-mail)'
        '';
      };
    };
  };

  # Carapace provides structured argument completion for a broad command set;
  # commands outside that set retain Fish's native and generated completions.
  programs.carapace = {
    enable = true;
    enableFishIntegration = true;
    enableBashIntegration = false;
    enableZshIntegration = false;
    environment.CARAPACE_MATCH = true;
  };
}
