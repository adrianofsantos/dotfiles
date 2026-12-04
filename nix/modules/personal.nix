{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    ipfetch
  ];

  homebrew = {
    casks = [
      "claude"
      "claude-code"
      "discord"
      "fuse-t"
      "proton-drive"
      "proton-mail"
      "proton-pass"
      "protonvpn"
      "telegram"
      "vlc"
      "whatsApp"
    ];
    brews = [
      "talosctl"
    ];
    masApps = {
      "HP Smart" = 1474276998;
      "Keynote" = 361285480;
      "Numbers" = 361304891;
      "Pages" = 361309726;
    };
  };
}
