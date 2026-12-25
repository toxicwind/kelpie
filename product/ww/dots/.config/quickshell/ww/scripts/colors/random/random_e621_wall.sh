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
illogicalImpulseConfigPath="$HOME/.config/illogical-impulse/config.json"

# Parse userAgent from the config using awk
userAgent=$(awk -F'"userAgent": "' '/"userAgent":/ {split($2, a, "\""); print a[1]}' "$illogicalImpulseConfigPath" 2>/dev/null)
if [ -z "$userAgent" ]; then
    userAgent="illogical-impulse-wallpaper-downloader/1.0 (by toxic)"
fi

# Request a random male furry artwork from e621 using the high-quality tags
response=$(curl -s -A "$userAgent" "https://e621.net/posts.json?tags=male%20anthro%20rating:s%20score:%3E80%20-low_res%20-sketch%20-comic%20-text%20-monochrome%20-animated%20order:random&limit=1")

# Extract the url of the post's file using awk
link=$(echo "$response" | awk -F'"url":"' '{split($2, a, "\""); print a[1]}')

# Fallback to less restrictive tags if no high score image is found
if [ -z "$link" ] || [ "$link" == "null" ]; then
    response=$(curl -s -A "$userAgent" "https://e621.net/posts.json?tags=male%20anthro%20rating:s%20order:random&limit=1")
    link=$(echo "$response" | awk -F'"url":"' '{split($2, a, "\""); print a[1]}')
fi

if [ -n "$link" ] && [ "$link" != "null" ]; then
    # Extract extension using awk
    ext=$(echo "$link" | awk -F. '{print $NF}')
    downloadPath="$PICTURES_DIR/Wallpapers/random_wallpaper.$ext"
    
    # Parse current wallpaper path using awk
    currentWallpaperPath=$(awk -F'"wallpaperPath": "' '/"wallpaperPath":/ {split($2, a, "\""); print a[1]}' "$illogicalImpulseConfigPath" 2>/dev/null)
    if [ "$downloadPath" == "$currentWallpaperPath" ]; then
        downloadPath="$PICTURES_DIR/Wallpapers/random_wallpaper-1.$ext"
    fi
    rawPath="$PICTURES_DIR/Wallpapers/raw_wallpaper.$ext"
    curl -A "$userAgent" "$link" -o "$rawPath"
    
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
    echo "Failed to get image link from e621"
    exit 1
fi
