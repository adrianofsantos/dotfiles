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
      "Keynote" = 409183694;
      "Numbers" = 409203825;
      "Pages" = 409201541;
    };
  };
}
