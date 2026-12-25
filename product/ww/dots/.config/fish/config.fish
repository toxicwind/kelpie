# Commands to run in interactive sessions can go here
if status is-interactive
    # No greeting
    set fish_greeting

    # Use starship
    function starship_transient_prompt_func
        starship module character
    end
    if test "$TERM" != "linux"
        starship init fish | source
        enable_transience
    end
    
    # Colors: do NOT cat sequences.txt here. That file is a raw OSC palette
    # stream; dumping it at startup corrupts TUIs mid-frame, and the old
    # substitution pipeline left literal #$termN placeholders in it.
    # Palette emission is handled by applycolor.sh (guarded, opt-in).

    # Aliases
    # kitty doesn't clear properly so we need this workaround - kitty only
    if test "$TERM_PROGRAM" = "kitty"
        alias clear "printf '\033[2J\033[3J\033[1;1H'"
        alias celar "printf '\033[2J\033[3J\033[1;1H'"
        alias claer "printf '\033[2J\033[3J\033[1;1H'"
        alias ssh 'kitten ssh'
    end
    alias pamcan pacman
    alias q 'qs -c ww'
    if test "$TERM" != "linux"
        alias ls 'eza --icons=auto'
    end
end
