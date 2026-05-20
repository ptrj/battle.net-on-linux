#!/bin/bash
set -uo pipefail

SCRIPT_PATH="$(realpath "$0")"
SCRIPT_DIR="$(dirname "$SCRIPT_PATH")"

### ============================================================
### CONFIGURATION (defaults - override via start-battlenet.conf)
### ============================================================

GAMES_DIR="$HOME/Games/Battlenet"
SHADER_CACHE_DIR="$HOME/.cache/wow_shader_cache"
ICON_PATH="$HOME/.local/share/icons/battlenet.png"

PROTON_VARIANT="proton-cachyos-slr"

# Searched in order; first match wins.
PROTON_SEARCH_PATHS=(
  "/usr/share/steam/compatibilitytools.d"
  "$HOME/.steam/root/compatibilitytools.d"
  "$HOME/.local/share/Steam/compatibilitytools.d"
  "$HOME/.var/app/com.valvesoftware.Steam/.steam/steam/compatibilitytools.d"
)

WOW_EXE="/run/media/games/Wine/World of Warcraft/_retail_/Wow.exe"

# 1 = log Wine + Proton to ~/Games/Battlenet/debug-*.log
DEBUG=0

[[ -f "$SCRIPT_DIR/start-battlenet.conf" ]] && source "$SCRIPT_DIR/start-battlenet.conf"

### ============================================================
### INTERNAL
### ============================================================

PREFIX_DIR="$GAMES_DIR/prefix"
LAUNCHER_DIR="$GAMES_DIR/launcher"
WINE_PREFIX="$PREFIX_DIR/pfx"

PROTON_DIR=""
for _path in "${PROTON_SEARCH_PATHS[@]}"; do
  if [[ -d "$_path/$PROTON_VARIANT" ]]; then
    PROTON_DIR="$_path/$PROTON_VARIANT"
    break
  fi
done
unset _path

BATTLENET_URL="https://downloader.battle.net//download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live"
BATTLENET_INSTALLER="$LAUNCHER_DIR/Battle.net-Setup.exe"
BATTLENET_EXE="$WINE_PREFIX/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"
ICON_SOURCE="$SCRIPT_DIR/battlenet.png"

### ============================================================
### HELPER FUNCTIONS
### ============================================================

_setup_wine_env() {
  export DISPLAY="${DISPLAY:-:0}"
  export XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}"

  if [[ "$DEBUG" -eq 1 ]]; then
    local log_file="$GAMES_DIR/debug_$(date +'%F_%H-%M-%S').log"
    echo "    Debug logging enabled -> $log_file"
    exec > >(tee "$log_file") 2>&1
    export WINEDEBUG=err+all,warn+all,-fixme:uiautomation,-fixme:kernelbase,-fixme:ver
  fi

  # Battle.net launcher fixes: CEF blank login + BLZBNTBNA00000005 init stall
  export WINE_SIMULATE_WRITECOPY=1
  export WINEDLLOVERRIDES="locationapi=d"
}

_setup_proton_env() {
  _setup_wine_env

  if [[ -z "$PROTON_DIR" ]]; then
    echo "ERROR: Proton variant '$PROTON_VARIANT' not found in any of:" >&2
    printf '       %s\n' "${PROTON_SEARCH_PATHS[@]}" >&2
    echo "       Install it, or override PROTON_SEARCH_PATHS in start-battlenet.conf." >&2
    exit 1
  fi

  export WINEPREFIX="$WINE_PREFIX"
  export PROTONPATH="$PROTON_DIR"
  export GAMEID="umu-battlenet"

  [[ "$DEBUG" -eq 1 ]] && export PROTON_LOG=1

  # Tunable defaults (conf wins; clear with VAR= in conf)
  export PROTON_USE_NTSYNC="${PROTON_USE_NTSYNC:-1}"
  export AMD_VULKAN_ICD="${AMD_VULKAN_ICD:-RADV}"
  export STAGING_SHARED_MEMORY="${STAGING_SHARED_MEMORY:-1}"
  export __GL_SHADER_DISK_CACHE="${__GL_SHADER_DISK_CACHE:-1}"
  export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP="${__GL_SHADER_DISK_CACHE_SKIP_CLEANUP:-1}"

  # Path-based caches (use prefix-internal locations)
  export DXVK_STATE_CACHE_PATH="$PREFIX_DIR"
  export __GL_SHADER_DISK_CACHE_PATH="$SHADER_CACHE_DIR"
}

_run_with_prefix() {
  local -a pfx=()
  command -v game-performance >/dev/null 2>&1 && pfx+=( game-performance )
  command -v gamemode         >/dev/null 2>&1 && pfx+=( gamemode )
  if (( ${#pfx[@]} )); then
    "${pfx[@]}" "$@"
  else
    "$@"
  fi
}

_install_desktop() {
  local desktop_file="$HOME/.local/share/applications/battlenet.desktop"
  mkdir -p "$HOME/.local/share/applications" "$(dirname "$ICON_PATH")"
  if [[ -f "$ICON_SOURCE" ]]; then
    cp "$ICON_SOURCE" "$ICON_PATH"
    echo "    Icon copied: $ICON_SOURCE -> $ICON_PATH"
  else
    echo "    WARN: Icon not found at $ICON_SOURCE"
  fi
  cat > "$desktop_file" <<EOF
[Desktop Entry]
Name=Battle.net (Proton)
Comment=Battle.net over $PROTON_VARIANT
Exec=$SCRIPT_PATH run
Icon=$ICON_PATH
Terminal=false
Type=Application
Categories=Game;
StartupNotify=true
EOF
  echo "    .desktop file created: $desktop_file"
}

### ============================================================
### INSTALL STEPS
### ============================================================

step_packages() {
  echo "==> [packages] Installing system packages..."
  # lib32-* required for Battle.net Agent.exe (32-bit)
  sudo pacman -S --needed \
    proton-cachyos umu-launcher winetricks \
    lib32-vulkan-radeon lib32-mesa lib32-vulkan-icd-loader
}

step_dirs() {
  echo "==> [dirs] Creating directories..."
  mkdir -p "$WINE_PREFIX" "$LAUNCHER_DIR" "$SHADER_CACHE_DIR"
}

step_download() {
  echo "==> [download] Downloading Battle.net installer..."
  if [[ ! -f "$BATTLENET_INSTALLER" ]]; then
    wget "$BATTLENET_URL" -O "$BATTLENET_INSTALLER"
  else
    echo "    Installer already exists, skipping."
  fi
}

step_winetricks() {
  echo "==> [winetricks] Installing Wine components into prefix..."
  _setup_proton_env
  # dotnet48 excluded: conflicts with Wine-Mono and breaks Agent.exe
  WINEPREFIX="$WINE_PREFIX" winetricks -q corefonts win10
}

step_battlenet() {
  echo "==> [battlenet] First run of Battle.net installer..."
  echo "    !! CLOSE THE WINDOW WITHOUT LOGGING IN !!"
  read -rp "    Press ENTER to continue..."
  _setup_proton_env
  export WINEDLLOVERRIDES="${WINEDLLOVERRIDES};winedbg.exe=d"
  umu-run "$BATTLENET_INSTALLER"
}

step_desktop() {
  echo "==> [desktop] Installing .desktop file..."
  _install_desktop
}

step_fix_agent() {
  echo "==> [fix-agent] Killing Battle.net processes..."
  pkill -f "Battle.net" 2>/dev/null || true
  pkill -f wineserver 2>/dev/null || true
  echo "==> [fix-agent] Removing corrupted Agent directory..."
  rm -rf "$WINE_PREFIX/drive_c/ProgramData/Battle.net"
  echo "==> [fix-agent] Done. Run 'install battlenet' to retry."
}

### ============================================================
### COMMANDS
### ============================================================

cmd_dev() {
  local tool="${1:-}"
  _setup_proton_env
  case "$tool" in
    winetricks) winetricks ;;
    winecfg)    umu-run winecfg ;;
    regedit)    umu-run regedit ;;
    explorer)   umu-run explorer ;;
    taskmgr)    umu-run taskmgr ;;
    cmd)        umu-run cmd ;;
    shell)
      echo "    Launching shell with WINEPREFIX=$WINE_PREFIX"
      WINEPREFIX="$WINE_PREFIX" bash
      ;;
    kill)
      pkill -f "Battle.net" 2>/dev/null || true
      pkill -f wineserver 2>/dev/null || true
      echo "    All Wine processes killed."
      ;;
    logs)
      ls -lt "$GAMES_DIR"/debug_*.log 2>/dev/null | head -10 || echo "    No debug logs found."
      ;;
    *)
      echo "Usage: $(basename "$0") dev <tool>"
      echo ""
      echo "  winetricks - winetricks GUI (install/manage Wine components)"
      echo "  winecfg    - Wine configuration (drives, audio, Windows version)"
      echo "  regedit    - Wine registry editor"
      echo "  explorer   - Wine file explorer (browse prefix drives)"
      echo "  taskmgr    - Wine task manager"
      echo "  cmd        - Wine command prompt"
      echo "  shell      - bash shell with WINEPREFIX pre-set"
      echo "  kill       - kill all Wine/Battle.net processes"
      echo "  logs       - list recent debug log files"
      exit 1
      ;;
  esac
}

cmd_install() {
  local step="${1:-all}"
  case "$step" in
    all)
      step_packages
      step_dirs
      step_download
      step_winetricks
      step_battlenet
      echo ""
      echo "==> Installation complete. Run: $SCRIPT_PATH run"
      echo ""
      read -rp "    Install .desktop file? [y/N] " answer
      [[ "$answer" =~ ^[Yy]$ ]] && step_desktop
      ;;
    packages|dirs|download|winetricks|battlenet|desktop|fix-agent)
      "step_${step//-/_}"
      ;;
    *)
      echo "Unknown step: $step"
      echo "Available steps: packages | dirs | download | winetricks | battlenet | desktop | fix-agent"
      exit 1
      ;;
  esac
}

cmd_uninstall() {
  echo "This will permanently remove:"
  echo "  Prefix:       $PREFIX_DIR"
  echo "  Shader cache: $SHADER_CACHE_DIR"
  echo "  Desktop icon: $ICON_PATH"
  echo "  .desktop:     $HOME/.local/share/applications/battlenet.desktop"
  echo ""
  echo "  Game data outside the prefix (e.g. WoW at $(dirname "$WOW_EXE")) will NOT be removed."
  echo ""
  read -rp "  Are you sure? [y/N] " answer
  [[ "$answer" =~ ^[Yy]$ ]] || { echo "    Aborted."; exit 0; }
  rm -rf "$PREFIX_DIR"
  rm -rf "$SHADER_CACHE_DIR"
  rm -f "$ICON_PATH"
  rm -f "$HOME/.local/share/applications/battlenet.desktop"
  echo "==> Uninstall complete."
}

cmd_run() {
  _setup_proton_env
  # Battle.net launcher CEF: DXVK injection freezes on Wayland
  export PROTON_USE_WINED3D=1
  _run_with_prefix umu-run "$BATTLENET_EXE"
}

cmd_wow() {
  _setup_proton_env
  _run_with_prefix umu-run "$WOW_EXE"
}

### ============================================================
### MAIN
### ============================================================

_usage() {
  echo "Usage: $(basename "$0") <command> [step]"
  echo ""
  echo "  run                - launch Battle.net launcher"
  echo "  wow                - launch WoW directly, bypasses Battle.net"
  echo "  uninstall          - remove prefix, shader cache and desktop icon"
  echo "  install            - full installation (all steps)"
  echo "  install packages   - install system packages"
  echo "  install dirs       - create directories"
  echo "  install download   - download Battle.net installer"
  echo "  install winetricks - install Wine components"
  echo "  install battlenet  - first run of Battle.net installer"
  echo "  install desktop    - create .desktop file"
  echo "  install fix-agent  - kill processes + remove corrupted Agent"
  echo ""
  echo "  dev winetricks     - winetricks GUI"
  echo "  dev winecfg        - Wine configuration"
  echo "  dev regedit        - Wine registry editor"
  echo "  dev explorer       - Wine file explorer"
  echo "  dev taskmgr        - Wine task manager"
  echo "  dev cmd            - Wine command prompt"
  echo "  dev shell          - bash shell with WINEPREFIX pre-set"
  echo "  dev kill           - kill all Wine/Battle.net processes"
  echo "  dev logs           - list recent debug log files"
  echo ""
  echo "  See start-battlenet.conf.example for tunables (NVIDIA/AMD/DX12/MangoHud/...)."
  echo "  Set DEBUG=1 in start-battlenet.conf to log Wine + Proton."
  exit 1
}

case "${1:-}" in
  install)   cmd_install "${2:-all}" ;;
  uninstall) cmd_uninstall ;;
  run)       cmd_run ;;
  wow)       cmd_wow ;;
  dev)       cmd_dev "${2:-}" ;;
  *)         _usage ;;
esac
