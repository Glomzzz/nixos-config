{ lib, pkgs, ... }:
let
  # sddm-astronaut theme in the same Catppuccin Mocha colours, wallpaper and font as
  # the desktop: the wallpaper is the desktop asset, injected into the theme's
  # Backgrounds directory. The theme defaults to a 1920x1080 canvas; the laptop panel is
  # 2560x1600, so the canvas matches it and the greeter covers the whole screen.
  sddmTheme =
    (pkgs.sddm-astronaut.override {
      embeddedTheme = "astronaut";
      themeConfig = {
        ScreenWidth = "2560";
        ScreenHeight = "1600";
        Font = "Noto Sans CJK SC";
        FontSize = "13";
        RoundCorners = "20";
        HeaderText = "Welcome back, Glom";
        Background = "Backgrounds/e022.jpg";
        CropBackground = "true";
        DimBackground = "0.0";
        PartialBlur = "true";
        HaveFormBackground = "true";

        HeaderTextColor = "#cdd6f4";
        DateTextColor = "#cdd6f4";
        TimeTextColor = "#cdd6f4";
        FormBackgroundColor = "#1e1e2e";
        BackgroundColor = "#1e1e2e";
        DimBackgroundColor = "#1e1e2e";
        LoginFieldBackgroundColor = "#313244";
        PasswordFieldBackgroundColor = "#313244";
        LoginFieldTextColor = "#cdd6f4";
        PasswordFieldTextColor = "#cdd6f4";
        UserIconColor = "#89b4fa";
        PasswordIconColor = "#89b4fa";
        PlaceholderTextColor = "#a6adc8";
        WarningColor = "#f9e2af";
        LoginButtonTextColor = "#11111b";
        LoginButtonBackgroundColor = "#89b4fa";
        SystemButtonsIconsColor = "#cdd6f4";
        SessionButtonTextColor = "#cdd6f4";
        VirtualKeyboardButtonTextColor = "#cdd6f4";
        DropdownTextColor = "#cdd6f4";
        DropdownSelectedBackgroundColor = "#313244";
        DropdownBackgroundColor = "#1e1e2e";
        HighlightTextColor = "#cdd6f4";
        HighlightBackgroundColor = "#313244";
        HighlightBorderColor = "#89b4fa";
        HoverUserIconColor = "#b4befe";
        HoverPasswordIconColor = "#b4befe";
        HoverSystemButtonsIconsColor = "#b4befe";
        HoverSessionButtonTextColor = "#b4befe";
        HoverVirtualKeyboardButtonTextColor = "#b4befe";
      };
    }).overrideAttrs
      (old: {
        installPhase = (old.installPhase or "") + ''
          chmod u+w $out/share/sddm/themes/sddm-astronaut-theme/Backgrounds
          cp ${../../../assets/e022.jpg} $out/share/sddm/themes/sddm-astronaut-theme/Backgrounds/e022.jpg
        '';
      });
in
{
  # SDDM owns tty1; other VTs remain password-based recovery consoles. SDDM's PAM
  # stack includes login, which passes the password to GNOME Keyring.
  security.pam.services.login = {
    allowNullPassword = lib.mkForce false;
    enableGnomeKeyring = true;
  };

  # SDDM runs its greeter on Wayland under Weston kiosk, matching the Wayland desktop
  # without enabling an X server. Niri remains the default session.
  services.displayManager.sddm = {
    enable = true;
    theme = "sddm-astronaut-theme";
    wayland.enable = true;
    wayland.compositor = "weston";
    extraPackages = [ pkgs.kdePackages.qtmultimedia ];
  };

  environment.systemPackages = [ sddmTheme ];
}
