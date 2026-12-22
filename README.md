# Windows Debloat

Remove Windows 10 and 11 bloat **safely**: preinstalled junk apps, telemetry, ads, tips, Copilot, Bing in Start, Widgets and more. Every change can be undone.

- **Nothing changes until you press Apply.** Nothing is selected by default.
- **Undo for everything.** Before it changes a setting, it saves the original value. Undo puts back exactly what was there before.
- **Shows before it acts.** Every item shows its current state on your PC (Applied / Not applied / Installed / Not installed).
- **Restore point first.** A System Restore point is created before every Apply. If System Restore is off, it is turned on for the system drive and left on, and the log says so.
- **Plain, readable PowerShell.** No .exe and no downloads in the background. Read every line before you run it.
- **Windows Update control.** Stop automatic updates, or block them completely. These are opt-in, under *Advanced*.

> Looking for FPS / gaming tweaks? Those are in the separate [Game Booster](https://github.com/XJIV/Game-Booster) repo. This tool only removes bloat.

---

## How to run

### Option 1: download (easiest)

1. Download the latest ZIP from [Releases](https://github.com/XJIV/Windows-Debloat/releases) and extract it.
2. Double-click **`Run-Debloat.bat`**.
3. Click **Yes** when Windows asks for administrator permission.

Option 1 is the one we recommend. You get plain files you can read, check against `SHA256.txt` and run from your own disk. Some antivirus programs are wary of Option 2, because "download a script and run it straight from memory" (`irm ... | iex`) is also how malware gets onto PCs.

### Option 2: one command

Open **Terminal (Admin)** or **Windows PowerShell (Admin)** (right-click the Start button) and run:

```powershell
irm https://github.com/XJIV/Windows-Debloat/releases/latest/download/Windows-Debloat.ps1 | iex
```

Before running it, you can open that link in your browser and read the whole script.

---

## Using it

1. Wait a few seconds while it checks your PC. Each item shows its current state.
2. Pick a **preset** or tick items yourself:

| Preset | What it picks |
|---|---|
| **Minimal** | Privacy, ads and tips only. Nothing is uninstalled. |
| **Recommended** | Minimal, plus junk apps nobody needs (Bing News, Solitaire, Candy Crush and so on), Copilot, Bing in Start search, Widgets. |
| **Everything** | Recommended, plus apps some people do use (Clock, Camera, Phone Link, Outlook, Teams and so on) and extra services. |

   Presets only pick items that are not applied yet. They **never** pick *Advanced* items or apps like Media Player, Sticky Notes, the Xbox app or OneDrive. Tick those yourself if you want them gone.

3. Press **Apply selected**. You get a summary with any warnings before anything happens.
4. Changed your mind? Tick the items and press **Undo selected**.

**Save selection** / **Load selection** store your picks in a small JSON file, so you can use the same setup on every PC.

---

## Light vs HIGH

The ZIP has two windows. Both run the **same tool**: the same items, the same engine, the same safety (nothing picked at the start, nothing changes until you press Apply, a restore point first, undo for everything).

![Windows Debloat HIGH: a pufferfish made of letters shows how bloated Windows is](docs/screenshots/debloat-high-bloated.png)

| | Light | HIGH |
|---|---|---|
| Start it with | `Run-Debloat.bat` | `Run-Debloat-HIGH.bat` |
| Look | Plain dark window | A living picture: a pufferfish made only of letters. The more bloat, the rounder it is. Pick items and it shows how your Windows will look. Red means Windows Update is fully blocked |
| Command line (`-List`, `-Apply` ...) | Yes | No, use `Windows-Debloat.ps1` |
| One-command install (`irm ... \| iex`) | Yes | No, ZIP only |

HIGH notes:

- **Just want to look?** `Run-Debloat-HIGH.bat -Preview` opens HIGH without administrator rights, with made-up item states and Apply / Undo turned off. It changes nothing.
- The *Gaming* box holds the same few Gaming items as Light (Game Bar recording, Xbox services). HIGH is not a game booster. FPS tweaks stay in [Game Booster](https://github.com/XJIV/Game-Booster).

The picture is drawn by your graphics card with two small shader files in the `high` folder. You can read them: `scene.hlsl` and `letters.hlsl`. The `.cso` files are the same two files, compiled with `tools/build_shaders.py`. They can only draw. The fonts (VT323 and IBM Plex Mono) come with their own free licences in `high/fonts`.

**MOTION** (top right) switches the picture: **LIVE**, **CALM** (half speed) or **OFF**. It stops when the window is minimized, and goes to sleep 20 seconds after you switch to another program or a game. If Windows animations are turned off, it starts paused. On the author's laptop it uses about 10-15 % of one processor core and 10-15 % of the built-in graphics while the window is in front, and almost nothing when it sleeps. Without a graphics card (some remote desktops and virtual machines) the window works without the picture. You can also start it with `Run-Debloat-HIGH.bat -Motion OFF`.

---|---|---|
| Start it with | `Run-Debloat.bat` | `Run-Debloat-HIGH.bat` |
| Look | Plain dark window | "Radar Room": near-black screen, green phosphor text, a radar with one blip per item, a slowly moving background |
| Command line (`-List`, `-Apply` ...) | Yes | No, use `Windows-Debloat.ps1` |
| One-command install (`irm ... \| iex`) | Yes | No, ZIP only |

HIGH notes:

- **MOTION: LIVE / CALM / OFF** (top right) controls the moving background. It stops while the window is minimized. If Windows animations are turned off, it starts paused. On a PC without graphics acceleration (some remote desktops and virtual machines) it starts CALM. You can also start it with `Run-Debloat-HIGH.bat -Motion OFF`.
- The background uses a little CPU while it moves. Pick OFF if your PC is slow or on battery.
- **Just want to look?** `Run-Debloat-HIGH.bat -Preview` opens HIGH without administrator rights, with made-up item states and Apply / Undo turned off. It changes nothing.
- The *Gaming* tab holds the same few Gaming items as Light (Game Bar recording, Xbox services). HIGH is not a game booster. FPS tweaks stay in [Game Booster](https://github.com/XJIV/Game-Booster).

---

## What it never touches

These break Windows or other apps, so they are not on the list at all:

Microsoft Store, Windows Security, Microsoft Edge, WinGet / App Installer, WebView2, Calculator, Photos, Notepad, Paint, Snipping Tool, Terminal, video and image codecs, and the Xbox sign-in components that games need.

It also doesn't edit your `hosts` file. Blocking Microsoft servers there gets flagged by Microsoft Defender, and it can break certificate checks.

---

## Windows Update (Advanced)

Many people have had crashes from recent updates and want to decide when updates install. These items are under **Windows Update** and are never picked by a preset:

| Item | What happens |
|---|---|
| **Stop automatic updates** | Windows stops installing updates and restarting by itself. You can still install updates in *Settings > Windows Update* when you choose. |
| **Stop driver updates** | Windows Update stops replacing your GPU and other drivers. |
| **Stay on your current Windows version** | Blocks the big yearly upgrade. Monthly security updates still come. |
| **Fully block Windows Update** | Turns off the update services and points Windows Update at a server that doesn't exist. Nothing updates. |

**Warning:** a PC without updates misses security fixes. If you fully block updates, Microsoft Defender definitions and Microsoft Store updates may also stop. Check for updates yourself every so often. To turn updates back on, tick the item and press **Undo selected**.

---

## Undo and backups

- Original values are saved in `C:\ProgramData\WindowsDebloat\backup.json` before the first change.
- Logs are in `C:\ProgramData\WindowsDebloat\logs\`.
- **Removed apps** are reinstalled from the Microsoft Store with `winget` when you undo them. Microsoft has retired some old apps (Skype, People, Cortana, Mail and Calendar and others). Those **can't** be reinstalled, and the confirmation tells you before you remove them.
- If something goes badly wrong, use the restore point. Search Start for *Create a restore point*, then *System Restore*.

**"Some settings are managed by your organization"**: you may see this in Settings or Edge afterwards. It's normal. Several items use Windows policy settings, which is the official way to turn these features off. Undo removes them again.

---

## Command line

```powershell
.\Windows-Debloat.ps1 -List                                    # show every item and its state (changes nothing)
.\Windows-Debloat.ps1 -Preset Recommended -Apply               # apply a preset (asks first)
.\Windows-Debloat.ps1 -Ids Privacy.Telemetry,AI.Recall -Apply  # apply chosen items
.\Windows-Debloat.ps1 -Config my-pc.json -Apply                # apply a saved selection
.\Windows-Debloat.ps1 -Ids Taskbar.Widgets -Undo               # undo items
.\Windows-Debloat.ps1 -UndoAll                                 # undo everything this tool changed
```

Extra switches: `-Yes` (don't ask), `-NoRestorePoint`, `-NoExplorerRestart`.

---

## Antivirus

This is a plain-text PowerShell script, not a packed .exe, so most antivirus programs leave it alone. A debloater changes system settings by design, so a cautious scanner may still warn about it. You can read every line before running it. To check that your download matches the release, compare its hash with `SHA256.txt` from the release:

```powershell
Get-FileHash .\Windows-Debloat.ps1 -Algorithm SHA256
```

**HIGH** is plain text too: `Windows-Debloat-HIGH.ps1`, `Run-Debloat-HIGH.bat` and the scripts in `src\` and `high\`. It doesn't download anything, doesn't use encoded or hidden commands, doesn't touch Microsoft Defender settings, and the `.bat` only starts `powershell -NoProfile -ExecutionPolicy Bypass -File` on the local script. It still changes system settings when you press Apply, so a scanner can still flag it. `SHA256.txt` lists the hash of every HIGH file as well, so you can check them the same way:

```powershell
Get-FileHash .\Windows-Debloat-HIGH.ps1, .\Run-Debloat-HIGH.bat, .\src\*.ps1, .\high\*.* -Algorithm SHA256
```

If your antivirus flags a file, you can send it to Microsoft for a check at the Microsoft Security Intelligence "Submit a file" page.

---

## For contributors

```
Windows-Debloat.ps1       launcher: admin check, command line, opens the window
Windows-Debloat-HIGH.ps1  launcher for the HIGH window (-Preview, -Motion)
src/Engine.ps1            check / apply / undo / backup logic
src/Tweaks.ps1            every item, as data (start here to add or change items)
src/Gui.ps1               the Light window (WPF)
src/GuiHigh.ps1           the HIGH window (WPF); reuses the helpers in Gui.ps1
high/                     the look and the living picture of the HIGH window
tools/build_shaders.py    compiles high/*.hlsl to high/*.cso
tests/                    definition, engine and HIGH window tests (safe to run)
build.ps1                 makes dist/Windows-Debloat.ps1, the single file for releases
```

- Adding an item usually means adding one entry to `src/Tweaks.ps1`. The engine works out check, apply and undo for registry values, services, scheduled tasks and apps.
- Keep files **ASCII only**. Windows PowerShell 5.1 misreads UTF-8 files that have no BOM.
- Run the tests before a pull request:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Definitions.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Engine.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-GuiHigh.ps1
```

### Making a release

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File build.ps1
```

Upload `dist/Windows-Debloat.ps1`, `dist/SHA256.txt` and a ZIP of the repo (with `Run-Debloat.bat` and `Run-Debloat-HIGH.bat`) to a new GitHub Release.

---

## Requirements

Windows 10 or 11, Windows PowerShell 5.1 (built into Windows), administrator rights to apply changes.

## License

MIT. See [LICENSE](LICENSE). Use at your own risk. Always keep backups of important files.
