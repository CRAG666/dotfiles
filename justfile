set default-list
set script-interpreter := ['bash', '-euo', 'pipefail']
# Script recipes are written here, not to $XDG_RUNTIME_DIR, which a su shell leaves at root's
set tempdir := "/tmp"

home := home_directory()
src := justfile_directory()
host := trim(read("/proc/sys/kernel/hostname"))
uid := `id -u`

# su keeps root's runtime dir and bus: point systemctl --user and gsettings at this user's
export XDG_RUNTIME_DIR := "/run/user/" + uid
export DBUS_SESSION_BUS_ADDRESS := "unix:path=/run/user/" + uid + "/bus"

export PATH := home + "/.local/bin:/usr/local/bin:/usr/local/sbin:" + env("PREFIX", "/usr") + "/bin:/usr/bin/core_perl:" + home + "/.local/share/mise/shims"

# AUR: wl-kbptr
hypr_pkgs := "hyprland xdg-desktop-portal-hyprland hyprland-guiutils hyprland-qt-support hyprsunset hyprtoolkit hyprutils wl-kbptr hyprpolkitagent hyprshot pwvucontrol betterbird-bin"

# AUR: xdg-desktop-portal-termfilechooser-hunkyburrito-git
wayland_pkgs := "wl-clipboard qt6-wayland cliphist xdg-desktop-portal-termfilechooser-hunkyburrito-git xdg-desktop-portal-gtk libnotify"

# AUR: sway-scroll
scroll_pkgs := "sway-scroll xdg-desktop-portal-wlr awww swayidle wtype"

nvidia_pkgs := "linux-cachyos-nvidia-open egl-wayland nvidia-prime nvidia-utils cuda nvtop libva-nvidia-driver opencl-nvidia nvidia-container-toolkit"

laptop_intel_pkgs := "intel-gpu-tools intel-media-driver intel-ucode vulkan-intel"

laptop_amd_pkgs := "amd-ucode vulkan-radeon"

greetd_pkgs := "greetd quickshell"

zen_layout_pkgs := "python-lz4"

unbound_pkgs := "unbound"

dnscrypt_pkgs := "dnscrypt-proxy"

network_pkgs := "iwd impala bind"

dns_pkgs := unbound_pkgs + " " + dnscrypt_pkgs + " " + network_pkgs

ssh_pkgs := "openssh"

tailscale_pkgs := "tailscale"

syncthing_pkgs := "syncthing"

sunshine_pkgs := "sunshine"

moonlight_pkgs := "moonlight-qt"

# Skills every machine links into ~/.agents/skills; local/bin/agents-skills adds the rest per machine
shared_skills := "agents-strategy anydoc code-style-defaults senior-dev-principles"

p53_pkgs := "throttled"

p53_firmware := "linux-firmware-intel linux-firmware-nvidia linux-firmware-realtek linux-firmware-other linux-firmware-whence"

l14_firmware := "linux-firmware-amd linux-firmware-amdgpu linux-firmware-mediatek linux-firmware-realtek linux-firmware-other linux-firmware-whence"

# Remote MCP servers of claude and pi; opencode has its own copy of the URLs in harness/opencode/opencode.json
inciteful_mcp := "https://incitefulmed.com/academic/mcp"
openalex_mcp := "https://mcp.openalex.org/mcp"

systemd_enable := "sudo systemctl --now enable"
systemd_enable_user := "systemctl --user --now enable"

# Stow groups that link, status and rollback act on
link_groups := "home config bin data systemd harness"

# Print the host for the selfhost services behind Caddy on the P53: "localhost" there (where
# *.localhost resolves), the P53's nip.io name on the machines that reach it over the tailnet.
# Layouts and policies write it as __SELFHOST__, replaced on deploy.
[private]
[script]
selfhost-host:
    if [ "{{ host }}" = ThinkpadP53 ]; then
        echo localhost
        exit 0
    fi
    ip=$(tailscale status --json | jq -r '[.Peer[]? | select((.HostName | ascii_downcase) == "p53" or (.DNSName | startswith("p53."))) | .TailscaleIPs[0]][0] // empty')
    if [ -z "$ip" ]; then
        echo "The P53 is not on the tailnet: run just tailscale first" >&2
        exit 1
    fi
    echo "$ip.nip.io"

# Start this user's systemd instance when no login started it (su), stop before installing anything on a locked repo,
# and keep sudo's timestamp fresh while this run lasts (a password prompt left waiting times out and fails the step)
[private]
preflight:
    @sudo -v
    @(while kill -0 {{ just_pid() }} 2>/dev/null; do sudo -n -v; sleep 60; done) >/dev/null 2>&1 &
    @[ -S "$XDG_RUNTIME_DIR/bus" ] || sudo systemctl start "user@{{ uid }}.service"
    @git -C "{{ src }}" config --get filter.git-crypt.smudge >/dev/null \
        || { echo "The repo is locked: run git-crypt unlock first" >&2; exit 1; }

# Refuse to run outside a graphical session (the *-post recipes open the browser and set up Zen)
[private]
graphical:
    @[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ] || { echo "Run this from a terminal inside the graphical session" >&2; exit 1; }

# Install each etc/<file> of the repo as /etc/<file>
[private]
etc +files:
    for file in {{ files }}; do sudo install -Dm 644 "{{ src }}/etc/$file" "/etc/$file"; done

# Install packages, routing each to pacman (repo) or paru (AUR)
[private]
[script]
install-pkgs *pkgs:
    pkgs="{{ pkgs }}"
    if [ -z "$pkgs" ]; then exit 0; fi
    sync_pkgs=$(pacman -Slq)
    repo_pkgs=""
    aur_pkgs=""
    for pkg in $pkgs; do
        if grep -qx "$pkg" <<<"$sync_pkgs"; then
            repo_pkgs="$repo_pkgs $pkg"
        else
            aur_pkgs="$aur_pkgs $pkg"
        fi
    done
    failed=""
    if [ -n "$repo_pkgs" ]; then
        echo "==> pacman:$repo_pkgs"
        # --ask 4 answers yes to "remove the conflicting package?", which --noconfirm answers no
        if sudo pacman -S --needed --noconfirm --ask 4 $repo_pkgs; then
            sudo pacman -D --asexplicit $repo_pkgs >/dev/null
        else
            echo "  ✗ Failed repo install"
            failed="$failed$repo_pkgs"
        fi
    fi
    for pkg in $aur_pkgs; do
        echo "==> paru (AUR): $pkg"
        if paru -S --needed --noconfirm "$pkg"; then
            sudo pacman -D --asexplicit "$pkg" >/dev/null
        else
            echo "  ✗ Failed: $pkg"
            failed="$failed $pkg"
        fi
    done
    if [ -n "$failed" ]; then
        echo "==> Packages that failed:$failed" >&2
        exit 1
    fi
    echo "==> All packages installed successfully."

# Install the makepkg drop-in that builds packages for the native CPU
[private]
makepkg-conf: (etc "makepkg.conf.d/zz-native.conf")

# Install the fontconfig rule that repairs the Apple fonts' family names
[group('base')]
fonts: (etc "fonts/conf.d/50-apple-family-names.conf")
    sudo fc-cache -fs

# Ensure paru is installed and sync databases are fresh
[private]
[script]
bootstrap-paru:
    if [ -e /var/lib/pacman/db.lck ] && ! pgrep -x 'pacman|paru' >/dev/null; then
        echo "==> Removing the pacman lock an interrupted run left..."
        sudo rm /var/lib/pacman/db.lck
    fi
    echo "==> Refreshing the keyrings (an old ISO's keys reject newer packages)..."
    sudo pacman -Sy --needed --noconfirm $(pacman -Qq archlinux-keyring cachyos-keyring 2>/dev/null)
    echo "==> Upgrading the system (Arch does not support partial upgrades)..."
    sudo pacman -Su --noconfirm --ask 4
    echo "==> Installing paru if necessary..."
    sudo pacman -S --needed --noconfirm paru || { echo "Error installing paru"; exit 1; }

# Apply base system configuration (keyd, sysctl, services)
[private]
[script]
system-config: (etc "sysctl.d/99-sysctl.conf") keyd
    echo "==> Enabling services..."
    {{ systemd_enable }} ananicy-cpp bluetooth

# Install /etc/keyd from the repo and load it (keyboard layers and macros)
[group('base')]
[script]
keyd:
    keyd check "{{ src }}/etc/keyd/default.conf"
    echo "==> Configuring keyd..."
    sudo rm -rf /etc/keyd.new
    sudo cp -r "{{ src }}/etc/keyd" /etc/keyd.new
    sudo rm -rf /etc/keyd
    sudo mv /etc/keyd.new /etc/keyd
    sudo systemctl enable keyd
    # restart, not enable --now + reload: right after a first start keyd's socket may not be up yet
    sudo systemctl restart keyd

# Install Arch Linux packages (pkglist.txt and pkglist-aur.txt) and apply base system configuration
[group('base')]
install: makepkg-conf bootstrap-paru (install-pkgs `grep -hvE '^\s*(#|$)' pkglist.txt pkglist-aur.txt`) fonts system-config

# Run Stow with ACTION on link groups: home, config, bin, data, systemd, harness, termux
[private]
[script]
stow action +groups:
    pkg() {
        mkdir -p "$2"
        if [ "{{ action }}" = --restow ]; then
            # The repo is the source of truth: delete whatever in the target stands where a link goes
            { stow --restow --simulate --dir="$1" --target="$2" "${@:3}" 2>&1 || true; } \
                | sed -nE 's/^  \* (cannot stow .+ over existing target (.+) since .+|existing target is not owned by stow: (.+))$/\2\3/p' \
                | while IFS= read -r conflict; do
                    if [ -n "$conflict" ]; then rm -rfv -- "$2/$conflict"; fi
                done
        fi
        stow {{ action }} --dir="$1" --target="$2" "${@:3}"
    }
    unlocked() {
        git -C "{{ src }}" config --get filter.git-crypt.smudge >/dev/null \
            || { echo "$1 holds git-crypt files and the repo is locked: run git-crypt unlock first" >&2; exit 1; }
    }
    for group in {{ groups }}; do
        echo "==> stow {{ action }} $group..."
        case "$group" in
            home) unlocked home && pkg "{{ src }}" "$HOME" home ;;
            config) pkg "{{ src }}" "$HOME/.config" config ;;
            bin) unlocked bin && pkg "{{ src }}/local" "$HOME/.local/bin" bin ;;
            data)
                unlocked data
                # Real dirs, so the caches update-mime-database and update-desktop-database write stay out of the repo
                mkdir -p "$HOME/.local/share/mime" "$HOME/.local/share/applications"
                pkg "{{ src }}/local" "$HOME/.local/share" share ;;
            systemd) pkg "{{ src }}/config/systemd" "$HOME/.config/systemd/user" --no-folding user ;;
            harness)
                pkg "{{ src }}/harness" "$HOME/.pi/agent" --no-folding pi
                pkg "{{ src }}/harness" "$HOME/.config/opencode" --no-folding opencode
                pkg "{{ src }}/harness" "$HOME/.claude" --no-folding claude ;;
            termux) pkg "{{ src }}" "$HOME/.termux" termux ;;
            *)
                echo "Unknown link group: $group" >&2
                exit 1 ;;
        esac
    done

# Show the links Stow would add in every link group and any conflict, without touching HOME
[group('base')]
status: (stow "--simulate --verbose" link_groups)

# List the deployed copies of etc/ that differ from the repo (files this machine never deployed are skipped); rerun their recipe to update them
[group('base')]
[script]
etc-status:
    git ls-files etc | while read -r file; do
        case "$file" in
            # fstab is a reference; the zen recipe merges policies.json with the package's
            etc/fstab | etc/zen/policies/policies.json) continue ;;
            etc/unbound/unbound-forward) deployed=/usr/local/bin/unbound-forward ;;
            *) deployed="/$file" ;;
        esac
        status=0
        sudo cmp -s "$file" "$deployed" || status=$?
        if [ "$status" -eq 1 ]; then echo "$deployed"; fi
    done

# Relink every group, e.g. after a git pull (Stow aborts without changes on a conflict), and reload the user units
[group('base')]
link: (stow "--restow" link_groups)
    systemctl --user daemon-reload
    update-mime-database "$HOME/.local/share/mime"

# Deploy the initial dotfiles and enable the repo's pre-commit checks
[group('base')]
init: preflight theme link systemd-user user-tools yazi-plugins uosc mpv-assets harness
    git -C "{{ src }}" config core.hooksPath githooks

# List explicitly installed packages that nothing declares, and pkglist entries that are not installed
[group('base')]
[script]
drift:
    lists=("{{ src }}/pkglist.txt" "{{ src }}/pkglist-aur.txt")
    declared=$(
        grep -hvE '^\s*(#|$)' "${lists[@]}"
        just --evaluate | sed -nE 's/^[a-z0-9_]+_(pkgs|firmware) +:= "(.*)"$/\2/p'
    )
    echo "==> Installed explicitly but not declared:"
    comm -23 <(pacman -Qqe | sort) <(tr ' ' '\n' <<<"$declared" | sort -u)
    echo "==> In pkglist but not installed:"
    comm -13 <(pacman -Qq | sort) <(grep -hvE '^\s*(#|$)' "${lists[@]}" | sort -u)

# Remove the links Stow created for link/init
[group('base')]
[script]
rollback: (stow "--delete" link_groups)
    systemctl --user daemon-reload || true
    dst="$HOME/.pi/agent/themes/eyes.json"
    if [ -f "$dst" ]; then rm -v "$dst"; fi
    echo "==> Rollback complete."

# Apply the eyes theme (active symlinks + claude/opencode themes)
[group('base')]
theme:
    @echo "==> Applying eyes theme (creates the gitignored active symlinks)..."
    @{{ src }}/local/bin/eyes-theme auto

# Install user-level tools without AUR (cht.sh + mise tools + neovim nightly via bob + tridactyl native messenger + Spotlight's recent-files lister)
[group('base')]
[script]
user-tools:
    echo "==> Installing cht.sh into ~/.local/bin..."
    mkdir -p "$HOME/.local/bin"
    curl -fsSL https://raw.githubusercontent.com/chubin/cheat.sh/HEAD/share/cht.sh.txt -o "$HOME/.local/bin/cht.sh"
    chmod +x "$HOME/.local/bin/cht.sh"
    echo "==> Installing the mise tools (config/mise/config.toml)..."
    # GitHub allows 60 unauthenticated API calls an hour; a logged-in gh lifts the cap
    if token=$(gh auth token 2>/dev/null); then export GITHUB_TOKEN=$token; fi
    # Not fatal: the system steps after this do not need them
    mise install || echo "==> WARNING: some mise tools failed: rerun mise install" >&2
    echo "==> Installing neovim nightly with bob..."
    if command -v bob >/dev/null; then
        CFLAGS="-march=native" bob use nightly
    else
        echo "    bob not installed, skipping..."
    fi
    echo "==> Installing Tridactyl native messenger (user-level, no root)..."
    # Installer pinned by commit; it fetches the latest messenger release
    curl -fsSL https://raw.githubusercontent.com/tridactyl/native_messenger/9169bc51c36d75354ba9763094506c2d9bf341f2/installers/install.sh | sh
    echo "==> Building spotlight-recent into ~/.local/bin..."
    # built outside the repo: a target/ in the config would be copied into every bench sandbox
    cargo build --release --locked --manifest-path "{{ src }}/config/quickshell/spotlight/recent/Cargo.toml" --target-dir "$HOME/.cache/spotlight/recent"
    install -m 755 "$HOME/.cache/spotlight/recent/release/spotlight-recent" "$HOME/.local/bin/"

# Dump Spotlight's live bookmarks and notes into the git-crypt'd SQL files in the repo
[group('apps')]
spotlight-export:
    python3 -I -c 'import sqlite3, sys, pathlib; [pathlib.Path(sys.argv[2], f"{n}.sql").write_text("\n".join(sqlite3.connect(pathlib.Path(sys.argv[1], f"{n}.db")).iterdump()) + "\n") for n in ("bookmarks", "notes")]' "${XDG_DATA_HOME:-$HOME/.local/share}/spotlight-data" "{{ src }}/local/share/spotlight"

# Replace Spotlight's live databases with the SQL dumps from the repo (the old ones are kept as .bak)
[group('apps')]
[script]
spotlight-import:
    live="${XDG_DATA_HOME:-$HOME/.local/share}/spotlight-data"
    mkdir -p "$live"
    for n in bookmarks notes; do
        [ -f "$live/$n.db" ] && mv "$live/$n.db" "$live/$n.db.$(date +%Y%m%d-%H%M%S).bak"
        python3 -I -c 'import sqlite3, sys, pathlib; sqlite3.connect(sys.argv[1]).executescript(pathlib.Path(sys.argv[2]).read_text())' "$live/$n.db" "{{ src }}/local/share/spotlight/$n.sql"
    done

# Install the yazi plugins pinned in config/yazi/package.toml into the gitignored config/yazi/plugins, discarding local edits to them
[group('apps')]
yazi-plugins:
    ya pkg install --discard

# Fetch the TeX Live 2024 tectonic bundle (community-hosted, pinned by sha256) and build the localhost/tectonic image
[group('apps')]
[script]
tectonic:
    bundle="$HOME/.local/share/tectonic/texlive2024-0312.ttb"
    if [ ! -f "$bundle" ]; then
        echo "==> Downloading the TeX Live 2024 bundle (1.8 GB)..."
        mkdir -p "${bundle%/*}"
        curl -fL --retry 3 -C - -o "$bundle.part" https://bebopbamf-tex.syd1.cdn.digitaloceanspaces.com/texlive2024-0312.ttb
        echo "baf8fe072c3bb8fe395fdf1dc44af3c5adc82786feffe980194d2acf9db2a4e7  $bundle.part" | sha256sum -c --quiet
        mv "$bundle.part" "$bundle"
    fi
    echo "==> Building localhost/tectonic..."
    podman build --pull=newer -t localhost/tectonic "{{ src }}/config/containers/tectonic"

# Pull the pandoc and texlive images used by local/bin/pandoc and local/bin/texlive-shim (tags must match those scripts)
[group('apps')]
latex-images:
    podman pull docker.io/pandoc/extra:latest
    podman pull docker.io/texlive/texlive@sha256:eab4fd9417b9cbbdf2bc4e74cba339b8430c74efe35232ec95eb648119ca5064

# Install or update uosc (mpv UI) to its latest release in the gitignored config/mpv/{scripts/uosc,fonts}
[group('apps')]
[script]
uosc:
    main="{{ src }}/config/mpv/scripts/uosc/main.lua"
    release=$(curl -fsSL https://api.github.com/repos/tomasklaen/uosc/releases/latest)
    latest=$(jq -er .tag_name <<<"$release")
    installed=none
    if [ -f "$main" ]; then
        installed=$(sed -n "s/^local uosc_version = '\(.*\)'$/\1/p" "$main")
    fi
    if [ "$installed" = "$latest" ]; then
        echo "==> uosc $latest is already the latest release"
        exit 0
    fi
    echo "==> Installing uosc $latest (installed: $installed)..."
    asset=$(jq -ec '.assets[] | select(.name == "uosc.zip")' <<<"$release")
    url=$(jq -er .browser_download_url <<<"$asset")
    sha256=$(jq -er '.digest | ltrimstr("sha256:")' <<<"$asset")
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    curl -fsSL -o "$tmp/uosc.zip" "$url"
    echo "$sha256  $tmp/uosc.zip" | sha256sum -c --quiet
    rm -rf "{{ src }}/config/mpv/scripts/uosc"
    bsdtar -xf "$tmp/uosc.zip" -C "{{ src }}/config/mpv" \
        --exclude 'scripts/uosc/bin/ziggy-darwin' --exclude 'scripts/uosc/bin/ziggy-windows.exe'

# Install or update the mpv shaders and thumbfast to their newest upstream versions in the gitignored config/mpv/{shaders,scripts}
[group('apps')]
[script]
mpv-assets:
    mpv="{{ src }}/config/mpv"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    mkdir "$tmp/shaders"
    # Anime4K's last release (2021) predates shaders on its default branch; FSRCNNX ships its shaders only as release assets
    echo "==> Downloading Anime4K (default branch) and FSRCNNX (latest release)..."
    curl -fsSL "https://api.github.com/repos/bloc97/Anime4K/git/trees/HEAD?recursive=1" \
        | jq -er '.tree[] | select(.type == "blob" and (.path | test("^glsl/.*\\.glsl$"))) | .path' \
        | while read -r path; do
            curl -fsSL -o "$tmp/shaders/${path##*/}" "https://raw.githubusercontent.com/bloc97/Anime4K/HEAD/$path"
        done
    fsrcnnx=$(curl -fsSL https://api.github.com/repos/igv/FSRCNN-TensorFlow/releases/latest \
        | jq -er '.assets[] | select(.name | test("^FSRCNNX_.*\\.glsl$")) | .browser_download_url')
    for url in $fsrcnnx; do
        curl -fsSL -o "$tmp/shaders/${url##*/}" "$url"
    done
    echo "==> Downloading nnedi3, CAS, FSR, NVScaler, KrigBilateral and SSimDownscaler (default branch, latest gist revisions)..."
    for url in \
        https://raw.githubusercontent.com/bjin/mpv-prescalers/HEAD/nnedi3-nns{16,32,64,128,256}-win8x6.hook \
        https://gist.githubusercontent.com/agyild/bbb4e58298b2f86aa24da3032a0d2ee6/raw/CAS-scaled.glsl \
        https://gist.githubusercontent.com/agyild/82219c545228d70c5604f865ce0b0ce5/raw/FSR.glsl \
        https://gist.githubusercontent.com/agyild/7e8951915b2bf24526a9343d951db214/raw/NVScaler.glsl \
        https://gist.githubusercontent.com/igv/a015fc885d5c22e6891820ad89555637/raw/KrigBilateral.glsl \
        https://gist.githubusercontent.com/igv/36508af3ffc84410fe39761d6969be10/raw/SSimDownscaler.glsl; do
        curl -fsSL -o "$tmp/shaders/${url##*/}" "$url"
    done
    echo "==> Downloading thumbfast (default branch)..."
    curl -fsSL -o "$tmp/thumbfast.lua" https://raw.githubusercontent.com/po5/thumbfast/HEAD/thumbfast.lua
    mkdir -p "$mpv/shaders" "$mpv/scripts"
    cp "$tmp"/shaders/* "$mpv/shaders/"
    cp "$tmp/thumbfast.lua" "$mpv/scripts/"

# Install the AI harness configs (pi, claude, opencode) with their one system prompt (harness/pi/APPEND_SYSTEM.md) + shared skills + the Inciteful and OpenAlex MCP servers + herdr-core and herdr-app
[group('base')]
[script]
harness: (stow "--restow" "harness")
    echo "==> Installing herdr-core (mise) and, if missing, herdr-app (it updates itself)..."
    mise install aqua:herdrdev/herdr-core || echo "==> WARNING: herdr-core failed: the herdr-app installer brings its own" >&2
    if ! command -v herdr-app >/dev/null; then
        # The installer adds its own herdr-core unless one is on PATH
        curl -fsSL https://releases.herdr.dev/app/install.sh | PATH="$(mise where aqua:herdrdev/herdr-core):$PATH" sh
    fi
    # Claude saves /model and /effort in settings.json: install a copy, merged so the keys only the installed file has
    # survive (the repo wins on the rest)
    tracked="{{ src }}/harness/claude/settings.json"
    installed="$HOME/.claude/settings.json"
    if [ -f "$installed" ] && [ ! -L "$installed" ]; then
        if [ ! -f "$installed.bak" ]; then cp -v "$installed" "$installed.bak"; fi
        merged=$(jq -s '.[0] * .[1]' "$installed" "$tracked")
        install -m 644 /dev/stdin "$installed" <<<"$merged"
    else
        install -m 644 "$tracked" "$installed"
    fi
    "{{ src }}/local/bin/agents-skills" add {{ shared_skills }}
    echo "==> Adding the Inciteful (claude, pi) and OpenAlex (pi) MCP servers..."
    if ! claude mcp get inciteful >/dev/null 2>&1; then
        claude mcp add --scope user --transport http inciteful "{{ inciteful_mcp }}"
    fi
    pi mcp add inciteful --url "{{ inciteful_mcp }}"
    pi mcp add openalex --url "{{ openalex_mcp }}"

# Link the user unit files and enable eyes-theme (timer + boot)
[group('base')]
systemd-user: (stow "--restow" "systemd")
    systemctl --user daemon-reload
    {{ systemd_enable_user }} eyes-theme.service eyes-theme.timer

# Mount the clouds of etc/fstab on demand (systemd automount); needs the remotes in `rclone config` first
[group('apps')]
[script]
rclone-mounts: (install-pkgs "rclone fuse3")
    block=$(sed -n '/^# Clouds/,$p' "{{ src }}/etc/fstab")
    remotes=$(awk '!/^#/ && NF { sub(/:.*/, "", $1); print $1 }' <<<"$block")
    targets=$(awk '!/^#/ && NF { print $2 }' <<<"$block")
    echo "==> Checking the rclone remotes ($(echo $remotes))..."
    configured=$(rclone listremotes 2>/dev/null || true)
    missing=()
    for r in $remotes; do
        if ! grep -qx "$r:" <<<"$configured"; then
            missing+=("$r – create it with: rclone config")
        elif ! rclone about "$r:" >/dev/null 2>&1; then
            missing+=("$r – log in again with: rclone config reconnect $r:")
        fi
    done
    if (( ${#missing[@]} )); then
        echo "  ✗ rclone is not configured yet:"
        printf '    %s\n' "${missing[@]}"
        echo "  Configure it first, then run: just rclone-mounts"
        exit 1
    fi
    echo "==> Giving root its own copy of the remotes (/etc/rclone/rclone.conf)..."
    sudo install -D -m 600 -o root -g root "$(rclone config file | tail -1)" /etc/rclone/rclone.conf
    sudo install -d -m 700 /var/cache/rclone
    echo "==> Adding the clouds block to /etc/fstab..."
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    { awk '/^# Clouds/ { skip = 1 } skip && /^#/ { next } { skip = 0 } $3 == "rclone" { next } 1' /etc/fstab; echo "$block"; } >| "$tmp"
    if cmp -s "$tmp" /etc/fstab; then
        echo "  already up to date"
    else
        findmnt --verify --tab-file "$tmp" >/dev/null
        sudo cp /etc/fstab /etc/fstab.bak
        sudo install -m 644 "$tmp" /etc/fstab
        echo "  previous fstab saved as /etc/fstab.bak"
    fi
    echo "==> Unmounting clouds mounted outside systemd..."
    for t in $targets; do
        mkdir -p "$t"
        unit=$(systemd-escape -p --suffix=automount "$t")
        if mountpoint -q "$t" && ! systemctl is-active -q "$unit"; then
            fusermount3 -u "$t"
        fi
    done
    echo "==> Starting the automounts..."
    sudo systemctl daemon-reload
    sudo systemctl restart remote-fs.target
    for t in $targets; do
        printf '  %s: %s\n' "$t" "$(systemctl is-active "$(systemd-escape -p --suffix=automount "$t")")"
    done

# Install greetd and the Quickshell greeter from etc/greetd (applies on the next boot)
[group('desktop')]
[script]
greetd: (install-pkgs greetd_pkgs)
    echo "==> Configuring greetd..."
    sudo cp -r "{{ src }}/etc/greetd" /etc/
    sudo install -m 644 "{{ src }}"/config/quickshell/{Theme,WText,DateBlock,Halo}.qml /etc/greetd/quickshell/
    sudo install -d -o greeter -g greeter /var/lib/qs-greeter
    # ly (CachyOS's Sway default) runs as ly@<tty>.service under multi-user.target, not as display-manager.service
    find /etc/systemd/system -name 'ly*@*.service' -printf '%f\n' | sort -u | while read -r unit; do sudo systemctl disable "$unit"; done
    # --force replaces the display-manager.service alias another greeter (sddm, gdm) holds
    sudo systemctl enable --force greetd

# Install packages required for Wayland; arteriole, the terminal, is built from ~/Git/arteriole/arch
[group('desktop')]
[script]
wayland: greetd (install-pkgs wayland_pkgs)
    echo "==> Enabling Electron/Chromium flags for Wayland..."
    "{{ src }}/wayland/enable-electron-flags.sh"
    echo "==> Installing the session launcher..."
    sudo install -m 755 "{{ src }}/wayland/scripts/wayland-run.sh" /usr/local/bin/
    sudo rm -f /usr/local/bin/{scroll,hypr}-run.sh

# Configure Hyprland (Wayland)
[group('desktop')]
[script]
hypr: wayland (install-pkgs hypr_pkgs)
    echo "==> Installing Hyprland sessions..."
    sudo install -Dm 644 "{{ src }}/wayland/sessions/hyprland-crag.desktop" \
        /usr/share/wayland-sessions/hyprland-crag.desktop

# Add newm to the greeter (Wayland) and raise the low priority it inherits from greetd; newm itself is built from ~/Git/newm
[group('desktop')]
newm: wayland (install-pkgs "xdg-desktop-portal-wlr") (etc "ananicy.d/newm.rules")
    sudo install -Dm 644 "{{ src }}/wayland/sessions/newm-auto.desktop" /usr/share/wayland-sessions/newm-auto.desktop
    sudo systemctl restart ananicy-cpp

# Configure Scroll (Wayland) and its GTK look
[group('desktop')]
[script]
scroll: wayland (install-pkgs scroll_pkgs)
    echo "==> Installing Scroll session..."
    sudo install -Dm 644 "{{ src }}/wayland/sessions/scroll-auto.desktop" \
        /usr/share/wayland-sessions/scroll-auto.desktop
    echo "==> Setting GTK cursor, icons, theme and fonts (dconf keeps them)..."
    gs() { gsettings set "org.gnome.desktop.$1" "$2" "$3"; }
    gs interface cursor-theme 'Adwaita'
    gs interface cursor-size 30
    gs interface icon-theme 'Macjaro'
    gs interface gtk-theme 'Adwaita'
    gs interface font-name 'SFProText Nerd Font Propo 13.5'
    gs interface document-font-name 'SFProText Nerd Font Propo 13.5'
    gs interface monospace-font-name 'SFMono Nerd Font Mono 13.5'
    gs wm.preferences titlebar-font 'SFProText Nerd Font Propo Bold 13.5'
    gs interface font-antialiasing 'rgba'
    gs interface font-hinting 'full'
    gs wm.preferences button-layout ':'

# Configure suspend-on-lid (skipped when docked); idle lock/DPMS via swayidle
[group('hardware')]
[script]
suspend: (etc "udev/rules.d/99-power-profile.rules" "systemd/logind.conf.d/10-lid.conf")
    echo "==> Applying the power-profile auto-switch udev rule..."
    sudo udevadm control --reload || true
    sudo udevadm trigger --subsystem-match=power_supply --action=change
    echo "==> Reloading systemd-logind to apply suspend on lid (skipped when docked)..."
    sudo rm -f /etc/systemd/logind.conf.d/10-lid-battery.conf
    # reload, not restart: restarting logind can end the running session
    sudo systemctl reload systemd-logind

# Configure Intel laptop (power management + Intel GPU)
[group('hardware')]
laptop-intel: suspend (install-pkgs laptop_intel_pkgs)

# Configure AMD laptop (power management + Radeon GPU)
[group('hardware')]
laptop-amd: suspend (install-pkgs laptop_amd_pkgs)

# ThinkPad configuration shared by the P53 and the L14: battery charge threshold + mic-mute LED
[group('hardware')]
[script]
thinkpad: (etc "udev/rules.d/99-battery-threshold.rules" "udev/rules.d/99-micmute-led.rules")
    echo "==> Applying the battery charge threshold and mic-mute LED udev rules..."
    sudo udevadm control --reload || true
    sudo udevadm trigger --subsystem-match=leds --sysname-match=platform::micmute --action=add

# Configure NVIDIA drivers (+ NVIDIA-only Scroll session and video decoding in Zen)
[group('hardware')]
nvidia: (install-pkgs nvidia_pkgs) (etc "environment")
    sudo install -Dm 644 "{{ src }}/wayland/sessions/scroll-nvidia.desktop" /usr/share/wayland-sessions/scroll-nvidia.desktop

# Create the zen-browser "Inaoe" profile, ask for the proxy LDAP login and save it there, apply zen/inaoe.json + install its .desktop launcher
[group('apps')]
[script]
inaoe:
    echo "==> Creating zen-browser profile 'Inaoe' (if missing)..."
    if grep -qs '^Name=Inaoe$' "$HOME/.config/zen/profiles.ini" 2>/dev/null; then
        echo "    Profile 'Inaoe' already exists, skipping..."
    else
        zen-browser --headless -CreateProfile "Inaoe"
    fi
    echo "==> Configuring proxy for profile 'Inaoe' (asks for your LDAP user and password)..."
    "{{ src }}/home/.scripts/configure_proxy.sh" "Inaoe"
    echo "==> Applying its essentials + pinned tabs..."
    just zen-layout Inaoe inaoe
    echo "==> Installing Inaoe icon + .desktop launcher..."
    install -Dm 644 "{{ src }}/local/applications/Inaoe.png" \
        "$HOME/.local/share/icons/hicolor/256x256/apps/Inaoe.png"
    mkdir -p "$HOME/.local/share/applications"
    ln -vsfn "{{ src }}/local/applications/Inaoe.desktop" "$HOME/.local/share/applications/Inaoe.desktop"
    gtk-update-icon-cache -q "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

# Apply zen/default.json (spaces, essentials, pinned tabs) + the eyes userChrome.css to the default Zen profile, and SearXNG as default search engine via policies
[group('apps')]
[script]
zen: (zen-layout "Default (release)" "default")
    selfhost=$(just selfhost-host)
    # /etc/zen/policies replaces the package's policies.json instead of merging, so carry its policies over
    jq -s '.[0] * .[1]' /opt/zen-browser-bin/distribution/policies.json "{{ src }}/etc/zen/policies/policies.json" \
        | sed "s/__SELFHOST__/$selfhost/g" \
        | sudo install -Dm 644 /dev/stdin /etc/zen/policies/policies.json

# Apply zen/<layout>.json plus the per-host bookmarks in zen/hosts/ and the eyes userChrome.css to a Zen profile (Zen must be closed)
[private]
[script]
zen-layout profile layout:
    python3 -c "import lz4" 2>/dev/null || just install-pkgs {{ zen_layout_pkgs }}
    if ! grep -qsx 'Name={{ profile }}' "$HOME/.config/zen/profiles.ini"; then
        # Zen creates its default profiles on its first start
        echo "==> Starting Zen once (headless) so it creates its profiles..."
        timeout 30 zen-browser --headless about:blank >/dev/null 2>&1 || true
    fi
    selfhost=$(just selfhost-host)
    extra="{{ src }}/zen/hosts/{{ host }}.json"
    if [ -f "$extra" ]; then
        fragment=$(cat "$extra")
    else
        echo "==> No zen/hosts/{{ host }}.json, skipping the per-host bookmarks"
        fragment='{"spaces":[]}'
    fi
    # Layouts and bookmarks write __SELFHOST__ where the selfhost host goes; the merge adds
    # zen/hosts/<host>.json on top of the shared layout (same space name) and appends the
    # spaces only that host declares. In the repo's zen/ so shortcuts.json and userChrome.css
    # stay next to it for zen_layout.py.
    merged=$(mktemp -p "{{ src }}/zen" .{{ layout }}-XXXXXX)
    trap 'rm -f "$merged"' EXIT
    jq --argjson extra "$fragment" '
        .spaces as $existing
        | .spaces |= (
            map(. as $space
                | ($extra.spaces // [] | map(select(.name == $space.name)) | .[0]) as $match
                | .essentials += ($match.essentials // [])
                | .pinned += ($match.pinned // []))
            + [$extra.spaces // [] | .[]
               | select(.name as $name | ([$existing[].name] | index($name)) == null)]
        )
    ' "{{ src }}/zen/{{ layout }}.json" \
        | sed "s/__SELFHOST__/$selfhost/g" >"$merged"
    "{{ src }}/home/.scripts/zen_layout.py" "{{ profile }}" "$merged"

# Configure unbound (local DNS resolver) + resolv.conf
[group('network')]
[script]
unbound: (install-pkgs unbound_pkgs) (etc "unbound/unbound.conf")
    echo "==> Fixing /etc/unbound ownership (unbound must write the trust anchor)..."
    sudo rm -f /etc/unbound/hagezi-pro.rpz
    # auto-trust-anchor-file must start from a valid anchor or unbound does not start; dnssec-anchors ships one
    if [ ! -f /etc/unbound/trusted-key.key ]; then sudo install -m 644 /etc/trusted-key.key /etc/unbound/trusted-key.key; fi
    # unbound.conf includes forward.d/*.conf: an empty dir is fine, a missing one stops unbound
    sudo install -d -m 755 /etc/unbound/forward.d
    sudo chown -R unbound:unbound /etc/unbound
    # restart, not enable --now: a running unbound would keep the old config
    sudo systemctl enable unbound
    sudo systemctl restart unbound
    if systemctl is-active -q NetworkManager; then
        echo "==> Keeping NetworkManager off resolv.conf until the network recipe replaces it..."
        printf '[main]\ndns=none\n' | sudo install -Dm 644 /dev/stdin /etc/NetworkManager/conf.d/dns.conf
        sudo systemctl reload NetworkManager
    fi
    echo "==> Disabling systemd-resolved and pointing resolv.conf at unbound..."
    sudo systemctl disable --now systemd-resolved 2>/dev/null || true
    just etc resolv.conf

# wifi-off-on-wired only on the L14: the P53 turns its Wi-Fi off in hardware when wired
network_etc := "iwd/main.conf systemd/system/iwd.service.d/wait-wlan0.conf systemd/network/20-wired.network systemd/system/unbound-forward.service" + if host == "ThinkpadL14" { " systemd/system/wifi-off-on-wired.service" } else { "" }

# Configure networking: iwd (wifi + own DHCP, leaves resolv.conf alone) + systemd-networkd (cable) + DNS egress probe
[group('network')]
[script]
network: (install-pkgs network_pkgs) (etc network_etc)
    echo "==> Masking systemd-networkd-wait-online (it blocks boot without a cable)..."
    sudo systemctl mask systemd-networkd-wait-online.service
    echo "==> Installing the unbound-forward probe..."
    sudo install -Dm 755 "{{ src }}/etc/unbound/unbound-forward" /usr/local/bin/unbound-forward
    sudo rm -f /etc/NetworkManager/conf.d/{dns,wifi_backend}.conf /etc/NetworkManager/dispatcher.d/90-unbound-forward
    sudo systemctl daemon-reload
    {{ systemd_enable }} unbound-forward.service
    if [ "{{ host }}" = ThinkpadL14 ]; then
        {{ systemd_enable }} wifi-off-on-wired.service
    else
        sudo systemctl disable --now wifi-off-on-wired.service 2>/dev/null || true
        sudo rm -f /etc/systemd/system/wifi-off-on-wired.service
    fi
    echo "==> Switching from NetworkManager to iwd + systemd-networkd (skipped over SSH)..."
    if [ -z "${SSH_CONNECTION:-}" ]; then
        if pacman -Q networkmanager >/dev/null 2>&1; then
            gum confirm "Remove NetworkManager (and its dependencies)?" || { echo "Aborted"; exit 1; }
            sudo systemctl disable --now NetworkManager
            # NetworkManager starts wpa_supplicant, which would keep the card from iwd
            sudo systemctl disable --now wpa_supplicant 2>/dev/null || true
            if ! sudo pacman -Rns --noconfirm networkmanager; then
                sudo systemctl mask NetworkManager
                echo "    Other packages need networkmanager: kept installed, masked"
            fi
        fi
        sudo systemctl unmask NetworkManager-wait-online.service
        sudo systemctl enable systemd-networkd iwd
        sudo systemctl restart systemd-networkd iwd
        echo "==> The Wi-Fi networks NetworkManager knew are gone: connect with impala"
    else
        echo "    SSH detected: run 'sudo systemctl disable --now NetworkManager && sudo systemctl enable --now systemd-networkd iwd' locally"
    fi

# Install AND (re)load the nftables firewall (avoids config drift)
[group('network')]
[script]
nftables: (etc "nftables.conf")
    sudo install -d -m 755 /etc/nftables/hosts
    sudo rm -f /etc/nftables/hosts/*.nft
    if [ -f "{{ src }}/etc/nftables/hosts/{{ host }}" ]; then
        sudo install -m 644 "{{ src }}/etc/nftables/hosts/{{ host }}" /etc/nftables/hosts/host.nft
    else
        echo "==> No host-specific nftables config for {{ host }} (skipping)"
    fi
    sudo nft -f /etc/nftables.conf
    {{ systemd_enable }} nftables

# SSH server reachable only over the tailnet (applies firewall + enables sshd)
[group('network')]
ssh: nftables (install-pkgs ssh_pkgs)
    {{ systemd_enable }} sshd

# P53: Sunshine stream host for the desktop, only over the tailnet (pair at https://<tailscale-ip>:47990)
[group('apps')]
[script]
sunshine: nftables (install-pkgs sunshine_pkgs)
    echo "==> Linking config/sunshine (replaces a ~/.config/sunshine that is not a symlink) and the drop-in that waits for /dev/uinput (else no mouse after boot)..."
    dst="$HOME/.config/sunshine"
    if [ -e "$dst" ] && [ ! -L "$dst" ]; then
        mv "$dst" "$dst.$(date +%Y%m%d-%H%M%S).bak"
    fi
    just stow --restow config systemd
    echo "==> Installing the sudoers rule that lets Sunshine lock the GPU clocks while streaming..."
    sudo visudo -cf "{{ src }}/etc/sudoers.d/sunshine-gpu-clocks"
    sudo install -m 440 "{{ src }}/etc/sudoers.d/sunshine-gpu-clocks" /etc/sudoers.d/
    systemctl --user daemon-reload
    echo "==> Enabling its user service (starts with graphical-session.target)..."
    systemctl --user enable app-dev.lizardbyte.app.Sunshine.service
    # Started now only inside a graphical session: from a TTY it has no display to capture
    if [ -n "${WAYLAND_DISPLAY:-}" ]; then systemctl --user restart app-dev.lizardbyte.app.Sunshine.service; fi

# L14: Moonlight client to stream the P53 desktop + its streaming settings
[group('apps')]
[script]
moonlight:
    if pgrep -x moonlight >/dev/null; then
        echo "Close Moonlight first: it rewrites its settings on exit" >&2
        exit 1
    fi
    just install-pkgs {{ moonlight_pkgs }}
    # Moonlight.conf also holds the pairing key and certificate, so only the settings are merged in
    echo "==> Merging config/moonlight/Moonlight.conf into Moonlight's settings..."
    conf="$HOME/.config/Moonlight Game Streaming Project/Moonlight.conf"
    if [ ! -f "$conf" ]; then
        install -Dm 644 "{{ src }}/config/moonlight/Moonlight.conf" "$conf"
        exit 0
    fi
    grep -q '^\[General\]$' "$conf" || printf '[General]\n' >>"$conf"
    grep -v '^\[' "{{ src }}/config/moonlight/Moonlight.conf" | while IFS='=' read -r name value; do
        if grep -q "^$name=" "$conf"; then
            sed -i "s|^$name=.*|$name=$value|" "$conf"
        else
            sed -i "/^\[General\]$/a $name=$value" "$conf"
        fi
    done

# Configure dnscrypt-proxy (DoH/443 egress, started by unbound-forward only on networks that block 53)
[group('network')]
[script]
dnscrypt: (install-pkgs dnscrypt_pkgs) (etc "dnscrypt-proxy/dnscrypt-proxy.toml")
    # unbound-forward starts it only where port 53 is blocked; this first start (at home) caches the resolver list
    sudo systemctl disable dnscrypt-proxy 2>/dev/null || true
    sudo systemctl start dnscrypt-proxy

# Configure the whole local DNS stack (unbound + dnscrypt + network); packages first, as a network that blocks port 53 has no DNS until the network step
[group('network')]
dns: (install-pkgs dns_pkgs) unbound dnscrypt network

# Install Tailscale + join the tailnet (base for P53 and L14)
[group('network')]
[script]
tailscale: nftables (install-pkgs tailscale_pkgs) (etc "default/tailscaled")
    # restart, not enable --now: a running tailscaled would keep the old /etc/default/tailscaled
    sudo systemctl enable tailscaled
    sudo systemctl restart tailscaled
    echo "==> Joining the tailnet (--accept-dns=false: resolv.conf stays on the local unbound)..."
    # The P53 keeps the tailnet name p53 that `ssh p53` and selfhost-host use
    sudo tailscale up --accept-dns=false {{ if host == "ThinkpadP53" { "--hostname=p53" } else { "" } }}

# Install Syncthing and enable its user service (devices and folders are paired by hand)
[group('network')]
[script]
syncthing: (install-pkgs syncthing_pkgs)
    {{ systemd_enable_user }} syncthing.service
    for _ in {1..30}; do syncthing cli config options local-ann-enabled get >/dev/null 2>&1 && break; sleep 1; done
    # Peers talk only over tailnet addresses: LAN discovery, relays, NAT mapping and STUN would just hit nftables
    for option in local-ann-enabled relays-enabled natenabled; do syncthing cli config options "$option" set false; done
    syncthing cli config options stun-keepalive-starts set 0

# Keep only the given firmware (marked explicit) and drop the linux-firmware meta with the rest
[private]
[script]
firmware *pkgs: (install-pkgs pkgs)
    if pacman -Q linux-firmware >/dev/null 2>&1; then
        echo "==> Removing the linux-firmware meta and the firmware this machine does not use..."
        sudo pacman -Rns --noconfirm linux-firmware || echo "    Kept linux-firmware: another package depends on it" >&2
    fi

# p53 and l14 run the network steps last: nftables lets only unbound out on port 53, and network replaces
# NetworkManager (its Wi-Fi is lost); the *-post recipes need the new network

# Install for ThinkPad P53 with NVIDIA (server SSH + Sunshine); then log in again, connect with impala and run p53-post
[group('machine')]
p53: preflight install init laptop-intel thinkpad nvidia syncthing scroll tectonic (firmware p53_firmware) (etc "sysctl.d/99-p53.conf" "tmpfiles.d/99-p53.conf") (install-pkgs p53_pkgs dns_pkgs) unbound dnscrypt nftables ssh sunshine zen inaoe network
    sudo sysctl --system
    sudo systemd-tmpfiles --create /etc/tmpfiles.d/99-p53.conf
    sudo install -Dm 644 "{{ src }}/etc/throttled.conf" /etc/throttled.conf
    {{ systemd_enable }} throttled
    sudo install -Dm 644 "{{ src }}/etc/greetd/P53.png" /etc/greetd/laptop.png

# Finish the P53 on the new network: join the tailnet
[group('machine')]
p53-post: graphical preflight tailscale

# Install for ThinkPad L14 Gen 4 (Ryzen 5, + client Moonlight, + SSH server for phone via Tailscale); then log in again, connect with impala and run l14-post
[group('machine')]
l14: preflight install init laptop-amd thinkpad syncthing moonlight scroll tectonic latex-images (firmware l14_firmware) (install-pkgs dns_pkgs) unbound dnscrypt nftables ssh network
    sudo sysctl --system
    sudo install -Dm 644 "{{ src }}/etc/greetd/L14_Gen4.png" /etc/greetd/laptop.png

# Finish the L14 on the new network: join the tailnet, then the Zen profiles that reach the P53's services through it
[group('machine')]
l14-post: graphical preflight tailscale zen inaoe

# Configure Termux on the Android phones: eyes colors by the hour + underline cursor
# Line by line, not [script]: Termux has no /tmp, the tempdir script recipes use (stow gets Termux's)
[group('machine')]
phone:
    pkg install -y stow
    JUST_TEMPDIR="$PREFIX/tmp" just stow --restow termux
    ln -sfn "{{ src }}/termux/eyes-theme.sh" "$PREFIX/etc/profile.d/eyes-theme.sh"
    sh "{{ src }}/termux/eyes-theme.sh"
    termux-reload-settings
