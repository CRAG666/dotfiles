#!/usr/bin/env bash

## define functions

Wall_Cycle() { # $1 = 1 (next) | -1 (previous)
    local -a Wallist
    mapfile -d '' -t Wallist < <(find "$(dirname "$getWall2")" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.gif" -o -iname "*.bmp" -o -iname "*.tiff" -o -iname "*.svg" -o -iname "*.webp" \) -print0)
    local i n=${#Wallist[@]}
    for ((i = 0; i < n; i++)); do
        if [ "${Wallist[i]}" = "${getWall2}" ]; then
            local idx=$(( (i + $1 + n) % n ))
            ws="${Wallist[idx]/$HOME/~}"
            sed -i "s+${getWall1}+${ws}+" "$BaseDir/wall.ctl"
            ln -fs "${Wallist[idx]}" "$BaseDir/wall.set"
            break
        fi
    done
}

Wall_Set() {
    local wallPath="$BaseDir/wall.set"

    if [ ! -f "$wallPath" ]; then
        echo "ERROR: Wallpaper file not found: $wallPath"
        exit 1
    fi

    : "${xtrans:=grow}"  # Default value if xtrans is empty
    : "${xpos:=center}"  # Default value if xpos is empty

    awww img "$wallPath" \
        --transition-bezier .43,1.19,1,.4 \
        --transition-type "$xtrans" \
        --transition-duration 1 \
        --transition-fps 60 \
        --transition-pos "$xpos"
}

# Quickshell light/dark per widget from ONE magick decode.
Post_Process() {
    if ! command -v magick > /dev/null 2>&1; then
        echo "WARNING: ImageMagick not found. Skipping widget light/dark."
        return
    fi

    local src="$BaseDir/wall.set"
    local thumb="$BaseDir/wall.thumb.png"

    # Per-widget light/dark from mean Rec.709 luminance behind each widget. Crops, in stdout order:
    #   dl date block  -> North 40%x29%   pl player -> South 22% then top 55%   sl system -> West 9%x50%
    # then the gauges' background: the left 8% in 24 mean colours, top to bottom.
    # The 64 px thumbnail is what Quickshell takes the wallpaper's colours from,
    # so it never decodes the full image for them.
    local out dl pl sl strip
    rm -f "$thumb.tmp"
    out=$(magick -define jpeg:size=2048x2048 "${src}[0]" -strip -resize 25% \
        \( +clone -resize 64x64 -write "png:$thumb.tmp" +delete \) \
        \( +clone -gravity North -crop 40%x29%+0+0 +repage -resize 1x1 -format '%[fx:0.2126*r+0.7152*g+0.0722*b]\n' -write info: +delete \) \
        \( +clone -gravity South -crop 50%x22%+0+0 +repage -gravity North -crop 100%x55%+0+0 +repage -resize 1x1 -format '%[fx:0.2126*r+0.7152*g+0.0722*b]\n' -write info: +delete \) \
        \( +clone -gravity West -crop 9%x50%+0+0 +repage -resize 1x1 -format '%[fx:0.2126*r+0.7152*g+0.0722*b]\n' -write info: +delete \) \
        -gravity West -crop 8%x100%+0+0 +repage -scale '1x24!' -depth 8 txt:- 2>/dev/null)
    { read -r dl; read -r pl; read -r sl; } <<< "$out"
    strip=$(tail -n +4 <<< "$out" | grep -o '#[0-9A-Fa-f]\{6\}' | paste -sd,)

    local wall thumbed=""
    wall=$(realpath "$src")
    [ -s "$thumb.tmp" ] && mv -f "$thumb.tmp" "$thumb" && thumbed=$thumb

    # wall= is the link's target, so Quickshell sees which image wall.set is
    # now without resolving it itself. Written whole and renamed into place:
    # Quickshell reloads it on every change and must never read it half done.
    local qs_state="${HOME}/.config/quickshell/theme.state"
    mkdir -p "$(dirname "$qs_state")"
    awk -v d="$dl" -v p="$pl" -v s="$sl" -v strip="$strip" -v wall="$wall" -v thumb="$thumbed" 'BEGIN{
        printf "date=%s\n",   (d != "" && d+0 > 0.6) ? "light" : "dark"
        printf "player=%s\n", (p != "" && p+0 > 0.6) ? "light" : "dark"
        printf "system=%s\n", (s != "" && s+0 > 0.6) ? "light" : "dark"
        if (strip != "") printf "strip=%s\n", strip
        printf "wall=%s\n", wall
        if (thumb != "") printf "thumb=%s\n", thumb
    }' > "$qs_state.tmp" && mv -f "$qs_state.tmp" "$qs_state"
}

## set variables

BaseDir="$(dirname "$(realpath "$0")")"

# Bootstrap wall.ctl / wall.set on a fresh clone (they're gitignored per-machine state).
WallDir="${HOME}/Pictures/wallpaperCicle"
if [ ! -s "$BaseDir/wall.ctl" ]; then
    seed="$(find "$WallDir" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \
        -o -iname '*.png' -o -iname '*.gif' -o -iname '*.bmp' \
        -o -iname '*.tiff' -o -iname '*.svg' -o -iname '*.webp' \) | sort | head -n1)"
    if [ -z "$seed" ]; then
        echo "ERROR: No wallpapers in $WallDir to bootstrap wall.ctl/wall.set" >&2
        exit 1
    fi
    printf '1|Catppuccin-Mocha|%s\n' "${seed/#$HOME/~}" > "$BaseDir/wall.ctl"
    ln -fs "$seed" "$BaseDir/wall.set"
elif [ ! -L "$BaseDir/wall.set" ]; then
    # Rebuild a missing/broken symlink from wall.ctl.
    cur="$(eval echo "$(awk -F'|' '$1 == "1" { print $3; exit }' "$BaseDir/wall.ctl")")"
    [ -f "$cur" ] && ln -fs "$cur" "$BaseDir/wall.set"
fi

getWall1="$(awk -F'|' '$1 == "1" { print $3; exit }' "$BaseDir/wall.ctl")"

if [ -z "$getWall1" ]; then
    echo "ERROR: Unable to fetch theme from $BaseDir/wall.ctl"
    exit 1
fi

getWall2="$(eval echo "$getWall1")"

if [ ! -f "$getWall2" ]; then
    echo "ERROR: Wallpaper not found at $getWall2"
    exit 1
fi

if [ ! -f "$BaseDir/wall.set" ]; then
    echo "ERROR: Wallpaper link is broken"
    exit 1
fi

## evaluate options

while getopts "nps:" option; do
    case $option in
    n) # set the next wallpaper
        xtrans="grow"
        Wall_Cycle 1
        ;;
    p) # set the previous wallpaper
        xtrans="outer"
        Wall_Cycle -1
        ;;
    s) # set a specific wallpaper (applied by the shared Wall_Set below)
        specificWall="$OPTARG"
        ln -fs "$specificWall" "$BaseDir/wall.set"
        sed -i "s+${getWall1}+${specificWall/$HOME/~}+" "$BaseDir/wall.ctl"
        ;;
    *) # invalid option
        echo "Usage: $0 [-n (next)] [-p (previous)] [-s <wallpaper_path>]"
        exit 1
        ;;
    esac
done

shift $((OPTIND - 1))
case $1 in
    1) xpos="top-left" ;;
    2) xpos="top-right" ;;
    3) xpos="bottom-right" ;;
    4) xpos="bottom-left" ;;
esac

## check awww daemon

if ! awww query > /dev/null 2>&1; then
    setsid -f awww-daemon > /dev/null 2>&1
    for _ in {1..50}; do
        awww query > /dev/null 2>&1 && break
        sleep 0.1
    done
fi

## set wallpaper

Wall_Set

# Background postprocess; kill any in-flight run so newest wallpaper wins.
ppPid="${XDG_RUNTIME_DIR:-/tmp}/awww-postprocess.pid"
[ -f "$ppPid" ] && kill "$(cat "$ppPid" 2>/dev/null)" 2>/dev/null
Post_Process &
echo $! > "$ppPid"
