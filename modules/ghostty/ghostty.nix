{...}: {
  programs.ghostty = {
    enable = true;
    settings = {
      font-family = "JetBrainsMono Nerd Font";
      background-opacity = 0.85;
      # background-blur requires compositor support not provided by Niri.
      # https://ghostty.org/docs/config/reference#background-blur
    };
  };
}
