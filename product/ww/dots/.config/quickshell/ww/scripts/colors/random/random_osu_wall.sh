#!/usr/bin/env bash

get_pictures_dir() {
    if command -v xdg-user-dir &> /dev/null; then
        xdg-user-dir PICTURES
        return
    fi

    local config_file="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"
    if [ -f "$config_file" ]; then
        local pictures_path
        pictures_path=$(source "$config_file" >/dev/null 2>&1; echo "$XDG_PICTURES_DIR")
        echo "${pictures_path/#\$HOME/$HOME}"
        return
    fi

    echo "$HOME/Pictures"
}

QUICKSHELL_CONFIG_NAME="ii"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
PICTURES_DIR=$(get_pictures_dir)
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "$PICTURES_DIR/Wallpapers"

userAgent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36"
response=$(curl -s -A "$userAgent" "https://osu.ppy.sh/api/v2/seasonal-backgrounds")

# Extract links using awk
links=($(echo "$response" | awk -v RS='"url":"' 'NR>1 {split($0, a, "\""); print a[1]}'))
images=${#links[@]}

if [ $images -gt 0 ]; then
    randomIndex=$((RANDOM % images))
    link=${links[$randomIndex]}
    ext=$(echo "$link" | awk -F. '{print $NF}')
    downloadPath="$PICTURES_DIR/Wallpapers/random_wallpaper.$ext"
    
    illogicalImpulseConfigPath="$HOME/.config/illogical-impulse/config.json"
    # Parse current wallpaper path using awk
    currentWallpaperPath=$(awk -F'"wallpaperPath": "' '/"wallpaperPath":/ {split($2, a, "\""); print a[1]}' "$illogicalImpulseConfigPath" 2>/dev/null)
    if [ "$downloadPath" == "$currentWallpaperPath" ]; then
        downloadPath="$PICTURES_DIR/Wallpapers/random_wallpaper-1.$ext"
    fi
    
    rawPath="$PICTURES_DIR/Wallpapers/raw_wallpaper.$ext"
    curl -s -A "$userAgent" "$link" -o "$rawPath"
    
    # Get dimensions using identify and awk
    dimensions=$(identify -format "%w %h" "$rawPath" 2>/dev/null)
    width=$(echo "$dimensions" | awk '{print $1}')
    height=$(echo "$dimensions" | awk '{print $2}')
    
    # Only upscale if image resolution is below standard Full HD (1920x1080)
    if [ -n "$width" ] && [ -n "$height" ] && ( [ "$width" -lt 1920 ] && [ "$height" -lt 1080 ] ); then
        # Run upscayl-bin to upscale to downloadPath
        if /usr/share/upscayl/bin/upscayl-bin -i "$rawPath" -o "$downloadPath" -m /usr/share/upscayl/models -n digital-art-4x -f "$ext" >/dev/null 2>&1; then
            rm "$rawPath"
        else
            mv "$rawPath" "$downloadPath"
        fi
    else
        mv "$rawPath" "$downloadPath"
    fi
    
    "$SCRIPT_DIR/../switchwall.sh" --image "$downloadPath"
else
    echo "Failed to get seasonal backgrounds from osu!"
    exit 1
fi
