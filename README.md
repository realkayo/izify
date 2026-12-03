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
  <img src="docs/screenshots/panel-kuromi.png" alt="izify themes" width="32%">
  <img src="docs/screenshots/panel-plugins.png" alt="izify plugins: Adblock and Download" width="32%">
  <img src="docs/screenshots/panel-gaara.png" alt="izify style settings" width="32%">
</p>

## Install

**1. Use the right Spotify.** izify does not work with the Microsoft Store version.
If you have it, uninstall it first (Settings → Apps → Spotify → Uninstall), then
install Spotify from the official installer:

> **[Download SpotifySetup.exe](https://download.scdn.co/SpotifySetup.exe)**

Open Spotify once and log in.

**2. Run this in PowerShell.** Press `Win`, type `PowerShell`, press `Enter`, paste:

```
irm https://raw.githubusercontent.com/realkayo/izify/main/install.ps1 | iex
```

No admin rights needed. Spotify restarts with izify loaded.

<p align="center">
  <img src="docs/screenshots/install.png" alt="izify installing in PowerShell" width="100%">
</p>

**3. That's it.** Open Spotify from its usual shortcut from now on.
izify starts with Windows and loads into Spotify on its own.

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
| **Lyrics** | Bigger, focused lyrics view with theme markers |
| **No ads** | Built-in Adblock: no audio ads, no banners, no breaks between songs |
| **Plugins** | Turn plugins on and off, or load your own |

Your settings are saved on your PC only.

## Uninstall

```
izify uninstall
```

This removes izify, its shortcuts and its auto-start. Spotify stays installed.

## Troubleshooting

**"Izify only works with Spotify from the official installer"**
You have the Microsoft Store version. Uninstall it and install
[SpotifySetup.exe](https://download.scdn.co/SpotifySetup.exe).

**Spotify opened but izify didn't show up**
Close Spotify fully (right-click the tray icon → Quit) and open it again from
the Start menu or desktop shortcut.

**Something else**
[Open an issue](https://github.com/realkayo/izify/issues) and paste the full
text from the PowerShell window. Don't share files from your AppData folder.

## For developers

PowerShell 5.1 and the .NET that ships with Windows. No Node, no Python.

```powershell
git clone https://github.com/realkayo/izify
cd izify
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 -Watch
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\installer.ps1
```

The tests use fixtures and don't need a real Spotify.

---

<p align="center">made by <a href="https://github.com/realkayo">@realkayo</a></p>
