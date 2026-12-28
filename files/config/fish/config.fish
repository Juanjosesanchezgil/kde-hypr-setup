if test -f /usr/share/cachyos-fish-config/cachyos-config.fish
    source /usr/share/cachyos-fish-config/cachyos-config.fish
end

fish_add_path ~/.local/bin

# Prompt Starship estilo cápsulas Noctalia Mocha
if status is-interactive; and command -q starship
    starship init fish | source
end
