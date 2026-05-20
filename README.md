# Battle.net Launcher (Proton)

A helper script for installing and running the Battle.net launcher (and World of Warcraft) on Linux via `umu-launcher` + a Proton variant (default: `proton-cachyos-slr`).

Tested on CachyOS / Arch.

## Requirements

- Arch-based distro with `sudo` access (the installer uses `pacman`)
- A working X11 / Wayland session
- A Proton variant installed under one of the searched `compatibilitytools.d` paths

## Files

- `start-battlenet.sh` - main script
- `start-battlenet.conf.example` - example overrides; copy to `start-battlenet.conf` to customize
- `battlenet.png` - icon used by the `.desktop` entry

## Quick start

```bash
chmod +x start-battlenet.sh

# Optional: copy and edit overrides (paths, Proton variant, GPU env vars, DEBUG=1, ...)
cp start-battlenet.conf.example start-battlenet.conf

# Full install (packages, prefix, winetricks, Battle.net setup, optional .desktop)
./start-battlenet.sh install

# Launch Battle.net
./start-battlenet.sh run

# Launch WoW directly (skips the launcher)
./start-battlenet.sh wow
```

During `install battlenet` the Battle.net setup window will appear - **close it without logging in** and press ENTER in the terminal to continue.

## Commands

### Run
| Command | Description |
| --- | --- |
| `run` | Launch the Battle.net launcher |
| `wow` | Launch WoW directly, bypassing Battle.net |
| `uninstall` | Remove prefix, shader cache, icon, `.desktop` (game data outside the prefix is kept) |

### Install (run individual steps if needed)
| Command | Description |
| --- | --- |
| `install` | Run all install steps |
| `install packages` | Install system packages via `pacman` |
| `install dirs` | Create prefix / cache / launcher directories |
| `install download` | Download the Battle.net installer |
| `install winetricks` | Install Wine components into the prefix |
| `install battlenet` | First run of the Battle.net installer |
| `install desktop` | Create the `.desktop` launcher entry |
| `install fix-agent` | Kill stuck processes + remove a corrupted `Agent` directory |

### Dev tools (operate on the prefix)
| Command | Description |
| --- | --- |
| `dev winetricks` | winetricks GUI |
| `dev winecfg` | Wine configuration |
| `dev regedit` | Wine registry editor |
| `dev explorer` | Wine file explorer |
| `dev taskmgr` | Wine task manager |
| `dev cmd` | Wine command prompt |
| `dev shell` | Bash shell with `WINEPREFIX` pre-set |
| `dev kill` | Kill all Wine / Battle.net processes |
| `dev logs` | List recent debug log files |

## Configuration

All defaults live at the top of `start-battlenet.sh` and can be overridden by creating `start-battlenet.conf` next to the script. The most common settings:

- `GAMES_DIR` - base directory for the prefix and logs (default: `~/Games/Battlenet`)
- `SHADER_CACHE_DIR` - shader cache location
- `PROTON_VARIANT` - name of the Proton folder under `compatibilitytools.d`
- `WOW_EXE` - full path to `Wow.exe` (used by the `wow` command)
- `DEBUG=1` - enable Wine + Proton logging to `$GAMES_DIR/debug_*.log`

See `start-battlenet.conf.example` for the full list, including GPU-specific tunables (AMD/RADV, NVIDIA/DLSS, VKD3D/DX12, Wayland, HDR, MangoHud).

## Troubleshooting

- **Battle.net Agent stuck / `BLZBNTBNA00000005`** - run `./start-battlenet.sh install fix-agent`, then `install battlenet` again.
- **Blank Battle.net login window** - already mitigated (`WINE_SIMULATE_WRITECOPY=1`, `PROTON_USE_WINED3D=1` for the launcher).
- **Proton not found** - install your chosen variant or add its path to `PROTON_SEARCH_PATHS` in the conf file.
- **Stuck Wine processes** - `./start-battlenet.sh dev kill`.
- **Need verbose logs** - set `DEBUG=1` in `start-battlenet.conf` and re-run.
