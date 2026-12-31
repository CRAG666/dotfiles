#!/bin/bash

show_help() {
    echo "Usage: $0 [-m MODE] COMPOSITOR"
    echo "  COMPOSITOR: scroll, hyprland or newm"
    echo "  -m MODE: Graphics mode (intel, nvidia, nvidia-only, amd); without it, picked from the GPUs and the power source"
    echo "           nvidia-only: leaves out the Intel GPU, assumes external monitor (no eDP)"
    exit "$1"
}

detect_power_mode() {
    for adapter in /sys/class/power_supply/A*/online; do
        if [ -f "$adapter" ] && [ "$(cat "$adapter")" = "1" ]; then
            echo "nvidia"
            return
        fi
    done
    echo "intel"
}

detect_mode() {
    if [ -n "$CARD_NVIDIA" ] && [ -n "$CARD_INTEL" ]; then
        detect_power_mode
    elif [ -n "$CARD_NVIDIA" ]; then
        echo "nvidia-only"
    elif [ -n "$CARD_AMD" ]; then
        echo "amd"
    else
        echo "intel"
    fi
}

# Prints the card and the render node of the GPU, one per line
detect_device() {
    local pci
    pci=$(lspci | grep -E '(VGA|3D)' | grep -iE "$1" | awk 'NR==1 {print $1}')
    [ -z "$pci" ] && return
    for link in /dev/dri/by-path/*"$pci"*; do
        [ -e "$link" ] && basename "$(readlink "$link")"
    done
}

set_default_env() {
    export XDG_CURRENT_DESKTOP=$1
    export XDG_SESSION_DESKTOP=$1
    export XDG_SESSION_TYPE=wayland
    export ELECTRON_OZONE_PLATFORM_HINT=wayland
    export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
    export QT_SCALE_FACTOR_ROUNDING_POLICY=RoundPreferFloor
    export GDK_BACKEND=wayland
    export TERMCMD="arteriole --title=yazi -e"
    export BROWSER=zen-browser
    export QT_QPA_PLATFORM="wayland;xcb"
    export QT_QPA_PLATFORMTHEME=xdgdesktopportal
    export QT_AUTO_SCREEN_SCALE_FACTOR=1
    export MOZ_ENABLE_WAYLAND=1
    export GDK_SCALE=1
    export GDK_DEBUG=portals
    export GTK_USE_PORTAL=1
    export GTK_IM_MODULE=simple
    export DISABLE_QT5_COMPAT=0
    export ANKI_WAYLAND=1
    export SDL_VIDEODRIVER=wayland
    export ECORE_EVAS_ENGINE=wayland_egl
    export ELM_ENGINE=wayland_egl
    export AVALONIA_GLOBAL_SCALE_FACTOR=1
    export XDG_SCREENSHOTS_DIR=~/Screenshots
    export CLUTTER_BACKEND=wayland
    export XCURSOR_THEME=Adwaita
    export XCURSOR_SIZE=30
    export MOZ_CURSOR_SIZE=30
}

# set_gpu_env LIBVA_DRIVER VDPAU_DRIVER RENDER_NODE
set_gpu_env() {
    export LIBVA_DRIVER_NAME=$1
    export VDPAU_DRIVER=$2
    export MOZ_WAYLAND_DRM_DEVICE=/dev/dri/$3
    export MOZ_DRM_DEVICE=/dev/dri/$3
}

set_nvidia_env() {
    set_gpu_env nvidia nvidia "$RENDER_NVIDIA"
    export GBM_BACKEND=nvidia-drm
    export __GLX_VENDOR_LIBRARY_NAME=nvidia
    export NVD_BACKEND=direct
}

MODE=""

while getopts ":m:h" opt; do
    case ${opt} in
    m) MODE=$OPTARG ;;
    h) show_help 0 ;;
    *)
        echo "Invalid option or missing argument: -$OPTARG" >&2
        show_help 1
        ;;
    esac
done

shift $((OPTIND - 1))

case "$1" in
scroll) DESKTOP=scroll START=scroll ;;
hyprland) DESKTOP=Hyprland START=start-hyprland ;;
newm) DESKTOP=newm START=start-newm ;;
*)
    echo "Invalid compositor '$1'" >&2
    show_help 1
    ;;
esac

{
    read -r CARD_INTEL
    read -r RENDER_INTEL
} < <(detect_device 'intel')
{
    read -r CARD_NVIDIA
    read -r RENDER_NVIDIA
} < <(detect_device 'nvidia')
{
    read -r CARD_AMD
    read -r RENDER_AMD
} < <(detect_device '\[AMD|\bATI\b|Advanced Micro Devices')

MODE=${MODE:-$(detect_mode)}
echo "Starting $DESKTOP in $MODE mode"

set_default_env "$DESKTOP"
case "$MODE" in
intel)
    set_gpu_env iHD va_gl "$RENDER_INTEL"
    ;;
nvidia)
    set_nvidia_env
    export WLR_DRM_DEVICES=/dev/dri/$CARD_INTEL:/dev/dri/$CARD_NVIDIA
    ;;
nvidia-only)
    set_nvidia_env
    export WLR_DRM_DEVICES=/dev/dri/$CARD_NVIDIA
    brightnessctl --device=intel_backlight set 0 &>/dev/null
    ;;
amd)
    set_gpu_env radeonsi radeonsi "$RENDER_AMD"
    export WLR_DRM_DEVICES=/dev/dri/$CARD_AMD
    ;;
*)
    echo "Invalid graphics mode '$MODE'" >&2
    show_help 1
    ;;
esac

# HDR in scroll needs Vulkan; newm exits with any renderer but GLES
[ "$DESKTOP" = scroll ] && export WLR_RENDERER=vulkan

"$START"

systemctl --user stop sway-session.target
