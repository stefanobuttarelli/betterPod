#!/bin/bash
# betterPod for Knulli.
LAUNCHER_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
GAMEDIR="$LAUNCHER_DIR/betterpod"
LEGACY_RUST_DIR="${BETTERPOD_RUST_DIR:-$LAUNCHER_DIR/betterpod-rust}"
export BETTERPOD_RUST_FROM_LAUNCHER=1
XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
controlfolder=""
if command -v knulli-version >/dev/null 2>&1; then
  # Modern Knulli configgen already supplies SDL mappings. Its legacy
  # PortMaster control can attempt to patch an obsolete Python path, so
  # betterPod uses the SDL mapping supplied by Knulli instead.
  if [ -z "${SDL_GAMECONTROLLERCONFIG:-}" ]; then
    controller_db="${SDL_GAMECONTROLLERCONFIG_FILE:-}"
    if [ ! -f "$controller_db" ] || [ ! -r "$controller_db" ]; then
      controller_db=/tmp/gamecontrollerdb.txt
    fi
    if [ -f "$controller_db" ] && [ -r "$controller_db" ]; then
      export SDL_GAMECONTROLLERCONFIG_FILE="$controller_db"
      export SDL_GAMECONTROLLERCONFIG="$(cat -- "$controller_db")"
    fi
  fi
else
  for folder in /opt/system/Tools/PortMaster /opt/tools/PortMaster "$XDG_DATA_HOME/PortMaster" /roms/ports/PortMaster; do
    if [ -f "$folder/control.txt" ]; then controlfolder=$folder; break; fi
  done
  if [ -n "$controlfolder" ]; then
    # Other firmware keeps the existing optional PortMaster integration.
    source "$controlfolder/control.txt"
    [ ! -f "$controlfolder/mod_${CFW_NAME:-}.txt" ] || source "$controlfolder/mod_${CFW_NAME}.txt"
    get_controls
    export SDL_GAMECONTROLLERCONFIG="${sdl_controllerconfig:-${SDL_GAMECONTROLLERCONFIG:-}}"
  fi
fi
[ -x "$GAMEDIR/betterpod" ] || { echo "Missing Rust app: $GAMEDIR/betterpod" >&2; exit 1; }
default_data="$GAMEDIR/rust-conf"
if [ -d "$LEGACY_RUST_DIR/conf" ]; then
  default_data="$LEGACY_RUST_DIR/conf"
fi
export BETTERPOD_RUST_DATA_DIR=${BETTERPOD_RUST_DATA_DIR:-$default_data}
export BETTERPOD_RUST_ASSETS_DIR=${BETTERPOD_RUST_ASSETS_DIR:-$GAMEDIR/assets}
export BETTERPOD_RUST_FULLSCREEN=${BETTERPOD_RUST_FULLSCREEN:-1}
# --- Options (remove a # to use one) -------------------------------------
# A and B follow the Anbernic labels. If they are swapped:
# export BETTERPOD_RUST_SWAP_AB=0
# The stick works like the arrows. To turn it like a click wheel instead:
# export BETTERPOD_RUST_STICK_WHEEL=1
# export BETTERPOD_RUST_WHEEL_STEP=15   # degrees of rotation per click (5-90)
# Ignore headphone and Bluetooth media buttons:
# export BETTERPOD_RUST_MEDIA_KEYS=0
# No automatic daily check for new versions (Software Update still checks):
# export BETTERPOD_RUST_AUTO_UPDATE_CHECK=0
# Disable vertical sync:
# export BETTERPOD_RUST_VSYNC=0
# Keep the Go database in place for the read-only importer.
legacy_conf="${BETTERPOD_DATA_DIR:-${MIYOOPOD_DATA_DIR:-$GAMEDIR/conf}}"
legacy_data="$legacy_conf"
if [ -r "$legacy_conf/datadir.txt" ]; then
  candidate=$(cat -- "$legacy_conf/datadir.txt")
  case "$candidate" in /*) [ ! -d "$candidate" ] || legacy_data="$candidate" ;; esac
fi
export BETTERPOD_RUST_LEGACY_CONF="$legacy_conf"
export BETTERPOD_RUST_PROTECTED_DATA="$legacy_data"
if [ -z "${BETTERPOD_RUST_IMPORT_CACHE:-}" ] && [ -f "$legacy_data/.miyoopod_library.json" ]; then
  export BETTERPOD_RUST_IMPORT_CACHE="$legacy_data/.miyoopod_library.json"
fi

if [ -z "${BETTERPOD_RUST_MUSIC_DIR:-}" ]; then
  if [ -r "$legacy_conf/musicdir.txt" ]; then
    candidate=$(cat -- "$legacy_conf/musicdir.txt")
    case "$candidate" in /*) [ ! -d "$candidate" ] || export BETTERPOD_RUST_MUSIC_DIR="$candidate" ;; esac
  fi
fi
if [ -z "${BETTERPOD_RUST_MUSIC_DIR:-}" ]; then
  if [ -d "${BETTERPOD_MUSIC_DIR:-${MIYOOPOD_MUSIC_DIR:-}}" ]; then
    export BETTERPOD_RUST_MUSIC_DIR="${BETTERPOD_MUSIC_DIR:-$MIYOOPOD_MUSIC_DIR}"
  elif [ -d /userdata/music ]; then export BETTERPOD_RUST_MUSIC_DIR=/userdata/music
  elif [ -d "$GAMEDIR/music" ]; then export BETTERPOD_RUST_MUSIC_DIR="$GAMEDIR/music"
  elif [ -d "$LEGACY_RUST_DIR/music" ]; then export BETTERPOD_RUST_MUSIC_DIR="$LEGACY_RUST_DIR/music"
  else export BETTERPOD_RUST_MUSIC_DIR="$GAMEDIR/music"; fi
fi
for protected in "$legacy_conf" "$legacy_data"; do
  if [ -d "$protected" ] && [ -d "$BETTERPOD_RUST_DATA_DIR" ] &&
      [ "$(cd -- "$BETTERPOD_RUST_DATA_DIR" && pwd -P)" = "$(cd -- "$protected" && pwd -P)" ]; then
    echo "Refusing to use the original betterPod database for Rust writes" >&2; exit 1
  fi
done
export LD_LIBRARY_PATH="$GAMEDIR/libs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/var/run}
export PULSE_SERVER=${PULSE_SERVER:-unix:/var/run/pulse/native}
export BETTERPOD_RUST_IDLE_FILE="/var/run/battery-saver/betterpod-rust-$$.pause"
old_governors=""
for file in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
  [ ! -f "$file" ] || old_governors="$old_governors $file=$(cat "$file" 2>/dev/null)"
done
bright_tool=$(command -v knulli-brightness 2>/dev/null || command -v batocera-brightness 2>/dev/null || true)
old_bright=""
# Both firmware helpers read a percentage with no arguments; a single
# numeric argument restores it ("get" is not their command-line API).
[ -z "$bright_tool" ] || old_bright=$("$bright_tool" 2>/dev/null)
frontend_state="$GAMEDIR/.frontend-audio.json"
app_log="$GAMEDIR/betterpod-rust.log"
app_pid=""
rotate_app_log() {
  local log=$1 previous next
  [ -s "$log" ] || return 0
  # Keep three nonempty sessions. On any failed rename, leave the current
  # log in place so this launch can append without losing its diagnostics.
  for previous in 2 1; do
    next=$((previous + 1))
    if [ -f "$log.$previous" ]; then
      [ ! -d "$log.$next" ] || return 1
      mv -f -- "$log.$previous" "$log.$next" || return 1
    fi
  done
  [ ! -d "$log.1" ] || return 1
  mv -f -- "$log" "$log.1"
}
cleanup() {
  trap - EXIT INT TERM HUP
  # A frozen frontend audio client can hold up the app's SDL shutdown.
  # Resume it and restore only its own streams before waiting for the app.
  "$GAMEDIR/betterpod" --frontend-audio release "$frontend_state" "$$" >> "$app_log" 2>&1 || true
  if [ -n "$app_pid" ] && kill -0 "$app_pid" 2>/dev/null; then
    kill -TERM "$app_pid" 2>/dev/null || true
    wait "$app_pid" 2>/dev/null || true
  fi
  "$GAMEDIR/betterpod" --frontend-audio finish "$frontend_state" "$$" >> "$app_log" 2>&1 || true
  rm -f -- "$BETTERPOD_RUST_IDLE_FILE"
  for pair in $old_governors; do
    file=${pair%%=*}; value=${pair#*=}
    [ ! -f "$file" ] || [ -z "$value" ] || printf '%s\n' "$value" > "$file" 2>/dev/null || true
  done
  case "$old_bright" in
    ''|*[!0-9]*) ;;
    *) "$bright_tool" "$old_bright" >/dev/null 2>&1 || true ;;
  esac
  if [ "$(type -t pm_finish)" = function ]; then pm_finish; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
es_pids=$(pidof emulationstation 2>/dev/null || true)
if ! rotate_app_log "$app_log"; then
  printf '\nLog rotation failed; preserving this log and appending the new session.\n' >> "$app_log"
fi
printf '\n--- betterPod session %s ---\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" >> "$app_log"
# pidof supplies numeric IDs. The Rust helper validates process start times,
# parks their verified audio streams, then freezes the matching frontends.
"$GAMEDIR/betterpod" --frontend-audio prepare "$frontend_state" "$$" $es_pids >> "$app_log" 2>&1 || exit 1
cd "$GAMEDIR" || exit 1
./betterpod >> "$app_log" 2>&1 &
app_pid=$!
wait "$app_pid"
result=$?
app_pid=""
exit "$result"
