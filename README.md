<div align="center">

<pre>
⠀⠀⠀⠀⠀⠀⣄⠀⠀⠀⣦⣤⣾⣿⠿⠛⣋⣥⣤⣀⠀⠀⠀⠀
⠀⠀⠀⠀⡤⡀⢈⢻⣬⣿⠟⢁⣤⣶⣿⣿⡿⠿⠿⠛⠛⢀⣄⠀
⠀⠀⢢⣘⣿⣿⣶⣿⣯⣤⣾⣿⣿⣿⠟⠁⠄⠀⣾⡇⣼⢻⣿⣾
⣰⠞⠛⢉⣩⣿⣿⣿⣿⣿⣿⣿⣿⠋⣼⣧⣤⣴⠟⣠⣿⢰⣿⣿
⣶⡾⠿⠿⠿⢿⣿⣿⣿⣿⣿⣿⣿⣈⣩⣤⡶⠟⢛⣩⣴⣿⣿⡟
⣠⣄⠈⠀⣰⡦⠙⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣟⡛⠛⠛⠁
⣉⠛⠛⠛⣁⡔⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⠥⠀⠀
⣭⣏⣭⣭⣥⣾⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⡿⢠
</pre>

# izify

**Spotify with no ads and no interruptions, plus themes, for Windows.**
One PowerShell command to install. Keeps working when Spotify updates.

![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-ffa8d1?style=flat-square)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-ffa8d1?style=flat-square)
![Spotify](https://img.shields.io/badge/Spotify-desktop%20installer-ffa8d1?style=flat-square)

</div>

<p align="center">
  <img src="docs/screenshots/panel-kuromi.png" alt="Izify theme picker with Kuromi selected" width="32%">
  <img src="docs/screenshots/panel-plugins.png" alt="izify plugins: Adblock and Download" width="32%">
  <img src="docs/screenshots/panel-gaara.png" alt="Gaara playback, lyrics and volume markers" width="32%">
</p>

## Install

Open **Windows PowerShell** as your regular user and paste this command.
If you already downloaded the ZIP, extract it and double-click **instalar.bat** instead.

```
irm https://raw.githubusercontent.com/realkayo/izify/main/install.ps1 | iex
```

| What's installed | What Izify does |
|---|---|
| Spotify Desktop | Reuses your installation. |
| No Spotify | Downloads the [official Spotify installer](https://www.spotify.com/download/windows/), checks its Spotify AB signature and starts setup. |
| Microsoft Store version | Asks before removing Spotify for your Windows account. Press **Y** to switch to Desktop. Pressing Enter keeps the Store app and cancels setup if Desktop is missing. |
| Both versions | Offers to remove the Store app. If you keep it, quit that app and use the Desktop shortcut. |

Removing the Store app may erase its local settings and offline downloads.
Izify checks the replacement before removal. If Spotify Setup fails after removal,
finish installing Desktop and run Izify again. No administrator rights are needed.

<p align="center">
  <img src="docs/screenshots/install.png" alt="izify installing in PowerShell" width="100%">
</p>

Spotify Desktop restarts when setup finishes. Sign in if prompted.
From then on, use the Spotify shortcut. Izify starts with Windows.

## Izify updates

Install **2.5.0** once to enable update notices. Earlier versions need to run the
installer again. The desktop monitor checks GitHub when Izify loads and every six
hours while Spotify is open.

- **Update** downloads the version shown and refreshes the panel. Keep Spotify open.
  Settings, shortcut backups and plugin files stay in place.
- **Ignore** hides only that version. Choose **Advanced → Check** to see it again.
- If GitHub is unreachable, the installed version keeps working. Izify retries
  after 30 minutes. Source checkouts use Git for updates.

## Spotify updates

You don't need to do anything. izify doesn't patch Spotify's files, it loads
into Spotify every time it starts. When Spotify updates, izify keeps working on
the new version. No reinstall.

## What you get

Click the round **izify** button in Spotify's top bar, next to the
notification bell. The panel opens on the right.

| | |
|---|---|
| **Themes** | Izify, Kuromi, Gaara, Ocean, Sunset, Pink, AMOLED, Light, Mist and Coffee, plus the stock Spotify look |
| **Colors and style** | Change colors, the background and the look of the app yourself |
| **Style → Player** | Choose time, lyrics and volume markers separately. Pick an icon or upload your own image. Choose **Theme pair** to link volume to playback. |
| **Background** | Pick a gradient or wallpaper. Click a slider value to restore its default. |
| **Undo and redo** | Use the header arrows to revisit up to 20 appearance changes. Ctrl+Z and Ctrl+Shift+Z work inside the panel outside text fields. |
| **Light mode** | Use the footer switch to cut effects and hide decorative backgrounds without losing your settings. |
| **Lyrics** | The marker follows the active line in synced lyrics and hides during instrumental breaks. Select **Off** to remove it. |
| **No ads** | Built-in Adblock: no audio ads, no banners, no breaks between songs |
| **Plugins** | Turn plugins on and off, or load your own |

Your settings are saved on your PC only. With the **Spotify** preset, changing a marker keeps the original colors, fonts and spacing.

The desktop monitor reconnects when Spotify reopens through the configured shortcut.
While idle, a small C# process checks the local connection. PowerShell exits after
startup and returns for updates, pending tasks or a renderer reload. A PowerShell
fallback keeps the monitor running if the native connection repeatedly fails.
Settings load on first open. After three minutes closed, Izify discards the menu
controls and keeps your tab, drafts and undo history. With Spotify hidden, the
monitor checks for sustained memory growth or high system memory use and can
release the closed controls after 30 seconds. Izify also drops references to old
lyrics and detached Gaara decorations. Spotify keeps control of playback, artwork
and its own caches. These optimizations run automatically in normal mode.

## Uninstall

```
izify uninstall
```

This removes Izify and its auto-start, and restores Spotify shortcuts.
Spotify Desktop stays installed. A removed Store app is not reinstalled.

## Troubleshooting

**Spotify setup failed**
Close Spotify and run the installer again in Windows PowerShell. If needed, install
[Spotify Desktop](https://www.spotify.com/download/windows/) directly, then retry Izify.
If Windows cannot verify the publisher, discard the download.

**Spotify opened but izify didn't show up**
Close Spotify fully (right-click the tray icon → Quit) and open it again from
the Start menu or desktop shortcut.

**Something else**
[Open an issue](https://github.com/realkayo/izify/issues) and paste the full
text from the PowerShell window. Don't share files from your AppData folder.

## For developers

PowerShell 5.1 and the .NET that ships with Windows. No Node, no Python.

- `instalar.bat -RemoveStoreSpotify` explicitly approves removing Store Spotify for the current account.
- `-NoAutoStart` skips Spotify setup, shortcut changes and automatic startup.
- `tools/spotify-setup.ps1` handles migration. `tools/auto-start.ps1` handles shortcuts, the launcher and monitoring.
- `preparar-github.bat` builds a clean ZIP under `release/`. Attach the ZIP to a
  GitHub Release. Keep generated archives, `dist/` and `release-manifest.json` out of Git.
- Set `VERSION` to a higher `major.minor.patch` number when publishing a release on
  `main`. Publish it together with the complete runtime. The updater reads the
  version and the package from the same commit in `realkayo/izify`.

```powershell
git clone https://github.com/realkayo/izify
cd izify
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 -Watch
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\installer.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\installer.ps1 -RejectStore
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\installer.ps1 -MigrateStore
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\spotify-setup.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\updates.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\headless.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\release.ps1
```

The tests use fixtures and don't need a real Spotify.

---

<p align="center">made by <a href="https://github.com/realkayo">@realkayo</a></p>
