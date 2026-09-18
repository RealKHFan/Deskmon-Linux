# Deskmon on Linux, with transparency

Run [Deskmon](https://creaturesaint.itch.io/deskmon), the Pokémon desktop pet by **creaturesaint**, on Linux through Proton. The background is see-through, so your mons walk over your wallpaper, and they stay clickable.

The scripts here also handle updates. When a new Deskmon version comes out, drop the zip into your Downloads folder and start Deskmon as usual.

> ⚠️ This is an **unofficial fan workaround**. It is not made or supported by the developer, so please don't report bugs from this setup to them. This repository contains **no game files**; you download Deskmon yourself from itch.io.

**Tested on:** Bazzite (KDE Plasma 6, Wayland), Proton Experimental, AMD GPU, Deskmon 0.2.3v2.
**Should work on:** any Linux with Steam and Proton. Keeping Deskmon above other windows (step 4) needs **KDE Plasma 6**.

---

## Requirements

- **Steam**, with **Proton Experimental** installed. In Steam, go to Library, filter by **Tools**, find "Proton Experimental", and install it. GE-Proton and other Proton versions are detected too, but Experimental is what this was tested with.
- **python3**, which comes preinstalled on almost every distro.
- **KDE Plasma 6**, only for step 4.

## Installation

### 1. Download this repository

Click the green **Code** button on this page, choose **Download ZIP**, and extract it. You can also clone it with git.

### 2. Run the installer

Open a terminal in the extracted folder and run:

```bash
bash install.sh
```

The installer asks three things:

1. **Which monitor Deskmon should live on.** On KDE it lists your monitors by name and resolution; elsewhere it asks for the resolution.
2. **The monitor number.** Proton numbers monitors like Windows does: your primary monitor is `1`, the others are `2`, `3`, and so on. If you're not sure, keep the suggestion; you can test other numbers in step 3.
3. **Whether Deskmon should start automatically** when you log in.

It installs everything to `~/Games/deskmon` and adds **Deskmon** to your app menu.

### 3. Download Deskmon and start it

1. Download the Windows zip from https://creaturesaint.itch.io/deskmon and leave it in your **Downloads** folder. You don't need to extract it.
2. Start Deskmon from a terminal the first time, so you can see what's happening:

   ```bash
   ~/Games/deskmon/deskmon.sh
   ```

You should see `Installing new build: ...` and then `deskmon patch: applied (colorkey mode).` The first start takes a minute while Proton sets itself up. Lines like `WARNING: radv is not a conformant Vulkan implementation` are harmless.

**Wrong monitor?** Close the game (`pkill -f deskmon.exe`) and try another number:

```bash
MONITOR=3 ~/Games/deskmon/deskmon.sh
```

When you've found the right number, put it into `~/Games/deskmon/settings.conf` (see [Settings](#settings)).

### 4. Keep it above other windows (KDE Plasma 6 only)

1. Start Deskmon.
2. In a terminal, run:
   ```bash
   ~/Games/deskmon/deskmon-window-rule.sh
   ```
3. When it says **"Click the Deskmon window now..."**, click on the game, for example on one of your mons.

This creates a KDE window rule, so Deskmon stays above other windows and is hidden from the taskbar and Alt+Tab. You only need to do this once.

From now on you can start Deskmon from your app menu. You can also right-click it there and choose **Pin to Task Manager** or **Add to Desktop**. To close it, use the **QUIT** button in the game's settings (the gear icon), or run `pkill -f deskmon.exe`.

---

## Settings

Your settings are in `~/Games/deskmon/settings.conf`. Only change the value after `:-`. For example, to use monitor 3, change `MONITOR="${MONITOR:-2}"` into `MONITOR="${MONITOR:-3}"`.

| Setting | Meaning |
|---|---|
| `WIN_W` / `WIN_H` | Resolution of the monitor Deskmon lives on |
| `MONITOR` | Monitor number (Windows numbering: primary = 1, then 2, 3, ...) |
| `MODE` | `colorkey` gives a see-through background. `solid` gives a black background, as a fallback. |

Any setting can also be given for a single start, for example `MODE=solid ~/Games/deskmon/deskmon.sh`.

## Updating Deskmon

Download the new zip from itch.io into your Downloads folder, then start Deskmon as usual. The launcher installs the new build, patches it, and keeps the last 3 builds. Your save isn't affected.

If a new version prints `code doesn't look as expected, NOT patching`, the developer changed the window code, and this patch needs an update for that version. Please open an issue.

## Updating these scripts

Download the new version of this repository and run `bash install.sh` again. Your settings are kept.

## Moving your save from Windows

On Windows, Deskmon saves in `%USERPROFILE%\AppData\LocalLow\creaturesaint\deskmon`. With this setup, that folder is here:

```
~/Games/deskmon/prefix/pfx/drive_c/users/steamuser/AppData/LocalLow/creaturesaint/deskmon
```

1. Start Deskmon once so the folder exists.
2. Close the game.
3. Replace that `deskmon` folder with your backup, which contains files like `dex.json`.

---

## How it works

Deskmon uses Windows-only tricks to make its window transparent and click-through. Under Proton (Wine), those tricks make the window shrink to nothing and ignore every click. `deskmon-linux-patch.py` changes three spots in the game's code (`Assembly-CSharp.dll`):

- The game no longer resizes its own window to 0×0.
- The click-through calls are removed.
- It uses a **color key** instead: pure black becomes see-through. Wine supports this.

The patch finds these spots by their code pattern, not by fixed position, so it keeps working on future builds unless the developer rewrites that code. In that case it changes nothing and tells you so. The original file is always kept as `Assembly-CSharp.dll.orig`, and every patch starts from that backup.

| File | Purpose |
|---|---|
| `install.sh` | Installs the scripts, creates your settings, app menu entry, and optional autostart |
| `deskmon.sh` | Launcher: installs the newest build from Downloads, patches it, starts it with Proton |
| `deskmon-linux-patch.py` | The patch for the game's window code |
| `deskmon-window-rule.sh` | KDE Plasma 6: keeps Deskmon on top and out of the taskbar |
| `uninstall.sh` | Removes everything again |

## Troubleshooting

| Problem | Fix |
|---|---|
| The terminal seems frozen after starting | That's normal: the terminal stays busy while the game runs. |
| `No Proton found` | Install Proton Experimental in Steam (Library, then Tools). If Steam or Proton is somewhere unusual, start it as `STEAM_DIR=/path/to/Steam ~/Games/deskmon/deskmon.sh` or `PROTON=/path/to/proton ~/Games/deskmon/deskmon.sh`. |
| `No deskmon build installed` | Put the Deskmon zip from itch.io into your Downloads folder. |
| The game opens on the wrong monitor | Try another number: `MONITOR=2`, `MONITOR=3`, and so on. |
| The window is invisible or glitchy | Set `MODE` to `solid` in `settings.conf`. |
| Mons are hidden behind a taskbar | That monitor has its own panel. Remove it or set it to auto-hide. |
| Parts of a Pokémon look like holes | Pure black pixels become see-through in colorkey mode. That's the trade-off of this method. |
| The window rule script can't read the class | Make sure Deskmon is running and that you clicked the game window itself. |

## Known limitations

- Pure black pixels anywhere in the game become see-through, not just the background.
- Deskmon's feature that lets mons stand on your open windows only sees Windows programs, so it won't see your Linux apps.
- Only tested on KDE Plasma 6 (Wayland). Other desktops may behave differently.

## Uninstall

```bash
~/Games/deskmon/uninstall.sh
```

This removes the launcher, the app menu entry, autostart, and the KDE rule. Your game builds and save are kept.

```bash
~/Games/deskmon/uninstall.sh --all
```

This removes **everything**, including your save.

## Credits

- **Deskmon** by [creaturesaint](https://creaturesaint.itch.io/deskmon). Support the developer and download the game only from the official page.
- Pokémon is © Nintendo / Creatures Inc. / GAME FREAK inc. This project is not affiliated with any of them.
