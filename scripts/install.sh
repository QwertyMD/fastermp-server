#!/bin/sh
# Install this repo's FasterMP server customization into an existing server folder.
#
# Copies server.toml and resources/{heist,qwerty-core,weapons} from this repo
# into the target FasterMP server folder. Anything replaced is first moved/copied
# into a timestamped backup folder inside the target:
#   .fastermp-backup-YYYYMMDD-HHMMSS/
#
# `weapons` takes the place of the stock resource of that name. Never touches
# sixm-server.key, sixm-server.cert, admins.txt, bans, or other stock resources. Refuses to run unless the target looks like a FasterMP server
# folder (sixm-server.exe, sixm-server, start.bat or server.toml present),
# unless --force is given.
#
# Usage: ./scripts/install.sh [--force] /path/to/sixm-server
set -eu

force=0
target=""
for arg in "$@"; do
    case "$arg" in
        --force) force=1 ;;
        -h|--help)
            echo "Usage: $0 [--force] /path/to/sixm-server"
            exit 0
            ;;
        -*)
            echo "Unknown option: $arg" >&2
            echo "Usage: $0 [--force] /path/to/sixm-server" >&2
            exit 1
            ;;
        *)
            if [ -n "$target" ]; then
                echo "Only one target folder allowed." >&2
                exit 1
            fi
            target="$arg"
            ;;
    esac
done

if [ -z "$target" ]; then
    echo "Usage: $0 [--force] /path/to/sixm-server" >&2
    exit 1
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo_root=$(dirname -- "$script_dir")

# --- Validate source -------------------------------------------------------
for path in "$repo_root/server.toml" \
            "$repo_root/resources/heist" \
            "$repo_root/resources/qwerty-core" \
            "$repo_root/resources/weapons"; do
    if [ ! -e "$path" ]; then
        echo "Missing in this repo: $path" >&2
        exit 1
    fi
done

# --- Validate target -------------------------------------------------------
if [ ! -d "$target" ]; then
    echo "Target folder does not exist: $target" >&2
    exit 1
fi
target_root=$(CDPATH= cd -- "$target" && pwd)

looks_like_server=0
for marker in sixm-server.exe sixm-server start.bat server.toml; do
    if [ -e "$target_root/$marker" ]; then
        looks_like_server=1
        break
    fi
done
if [ "$looks_like_server" -eq 0 ] && [ "$force" -eq 0 ]; then
    echo "Target does not look like a FasterMP server folder (none of: sixm-server.exe, sixm-server, start.bat, server.toml): $target_root" >&2
    echo "Run the server once first, or pass --force if you are sure." >&2
    exit 1
fi

# Preserve the server name chosen at first start ([list] name).
old_name_line=""
if [ -e "$target_root/server.toml" ]; then
    old_name_line=$(awk '/^\[list\]/{inlist=1} inlist && /^name[[:space:]]*=/{print; exit}' "$target_root/server.toml")
fi

# --- Backup whatever will be replaced --------------------------------------
stamp=$(date +%Y%m%d-%H%M%S)
backup_root="$target_root/.fastermp-backup-$stamp"
backed_up=""

if [ -e "$target_root/server.toml" ]; then
    mkdir -p "$backup_root"
    cp -p "$target_root/server.toml" "$backup_root/server.toml"
    backed_up="$backed_up server.toml"
fi
for name in heist qwerty-core weapons; do
    if [ -e "$target_root/resources/$name" ]; then
        mkdir -p "$backup_root/resources"
        mv "$target_root/resources/$name" "$backup_root/resources/$name"
        backed_up="$backed_up resources/$name"
    fi
done

# --- Install ---------------------------------------------------------------
cp "$repo_root/server.toml" "$target_root/server.toml"
if [ -n "$old_name_line" ]; then
    awk -v repl="$old_name_line" '
        /^\[list\]/{inlist=1}
        inlist && !done && /^name[[:space:]]*=/{print repl; done=1; next}
        {print}
    ' "$target_root/server.toml" > "$target_root/server.toml.tmp" \
        && mv "$target_root/server.toml.tmp" "$target_root/server.toml"
    echo "Preserved existing server name: $old_name_line"
fi
mkdir -p "$target_root/resources"
cp -R "$repo_root/resources/heist" "$target_root/resources/heist"
cp -R "$repo_root/resources/qwerty-core" "$target_root/resources/qwerty-core"
cp -R "$repo_root/resources/weapons" "$target_root/resources/weapons"
# What the scripts saved (marked banks, who chose a character) lives in the
# resource folders: bring it along.
for name in heist qwerty-core; do
    for file in store.json kvp.json; do
        if [ -e "$backup_root/resources/$name/$file" ]; then
            cp -p "$backup_root/resources/$name/$file" "$target_root/resources/$name/$file"
            echo "Kept saved data: resources/$name/$file"
        fi
    done
done

echo "Installed into: $target_root"
echo "  server.toml"
echo "  resources/heist"
echo "  resources/qwerty-core"
echo "  resources/weapons"
if [ -n "$backed_up" ]; then
    echo "Backed up replaced files to: $backup_root"
    for item in $backed_up; do
        echo "  $item"
    done
else
    echo "Nothing replaced; no backup needed."
fi
echo "Untouched: sixm-server.key, sixm-server.cert, admins.txt, bans, other stock resources."
if [ ! -e "$target_root/resources/chat" ]; then
    echo ""
    echo "WARNING: no stock resources found (resources/chat missing)."
    echo "This server.toml sets empty_world = true, which skips installing bundled"
    echo "default resources. On a fresh server: restore the generated default"
    echo "server.toml from the backup above (or delete server.toml), run start.bat"
    echo "once so stock resources install, stop the server, then run this installer again."
    echo "An existing initialized server with stock resources needs none of this."
fi
echo ""
echo "Next steps:"
echo "  1. Start the server (./sixm-server, or start.bat on Windows) in $target_root"
echo "  2. In the server console: resources   (heist, qwerty-core and weapons should be running)"
echo "     Added while it was already running? refresh, then start each one"
echo "  3. Join once yourself in Free Roam, then in the console: players, admin add #<your id>"
echo "  4. Mark a bank in game: stand at its front door, type /heistadmin (docs/HEIST.md)"
echo "  5. Invite friends: type invite in the console, send them the connect line (docs/REMOTE_PLAY.md)"
echo "  6. Heist: F3 (LB + D-pad left) opens the planning board; friends join your crew there"
