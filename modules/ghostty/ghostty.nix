{...}: {
  programs.ghostty = {
    enable = true;
    settings = {
      # Fresh windows start at home; tabs and splits keep their own defaults.
      # https://ghostty.org/docs/config/reference#window-inherit-working-directory
      working-directory = "home";
      window-inherit-working-directory = false;
      # Copy selections to both the system and primary selection clipboards.
      # https://ghostty.org/docs/config/reference#copy-on-select
      copy-on-select = "clipboard";
      font-family = "JetBrainsMono Nerd Font";
      theme = "Everforest Dark Hard";
      background-opacity = 0.95;
      # Include OpenCode's painted backgrounds; text remains opaque.
      # https://ghostty.org/docs/config/reference#background-opacity-cells
      background-opacity-cells = true;
      # background-blur requires compositor support not provided by Niri.
      # https://ghostty.org/docs/config/reference#background-blur
    };
  };
}
