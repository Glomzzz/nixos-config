{
  config,
  pkgs,
  ...
}: {
  programs.obs-studio.enable = true;

  # Celluloid embeds libmpv: retain decoding/quality preferences, but let its
  # GTK render context own video output instead of forcing gpu-next/Vulkan.
  # The mpv config is dotfiles/celluloid/mpv.conf, linked from the repo in modules/home/dotfiles/default.nix.
  dconf.settings."io/github/celluloid-player/celluloid" = {
    mpv-config-enable = true;
    # Celluloid expects a file URI here, not a plain filesystem path.
    mpv-config-file = "file://${config.xdg.configHome}/celluloid/mpv.conf";
    mpris-enable = true;
  };

  # pwvucontrol lives in desktop/niri/programs.nix. qpwgraph stays because a
  # patchbay is not the same thing as a mixer; EasyEffects supplies the EQ chain.
  home.packages = with pkgs; [
    alsa-utils
    celluloid
    easyeffects
    ffmpeg91
    gimp3
    qpwgraph
  ];
}
