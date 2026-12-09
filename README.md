<p align="center">
  <img src="https://files.catbox.moe/8pwr0b.png" alt="NSMW" width="100%">
</p>

<h1 align="center">NSMW</h1>

<p align="center">
  <sub>Hubs for a few Roblox games. One loader, one window, per-game features.</sub>
</p>

<p align="center">
  <a href="https://discord.gg/nsmw">
    <img src="https://img.shields.io/badge/discord-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Discord">
  </a>
</p>

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/loader.luau"))()
```

The loader checks `game.PlaceId` first. Anywhere else it sends a notification and stops before running hub code.

## Games

| Game | Place ID | Extra |
| :--- | :---: | :--- |
| [Dance Now!](https://www.roblox.com/games/101348054552567) | `101348054552567` | `filtergc`, `debug.getupvalues` |
| [Blade Ball](https://www.roblox.com/games/15234596844) | `15234596844` | `VirtualInputManager` |
| [My Anime Mine](https://www.roblox.com/games/79389059854988) | `79389059854988` | none |
| [Evade](https://www.roblox.com/games/9872472334) | `9872472334`<br>`10324347967` | `debug.getupvalue` |
| [Cursed Blade](https://www.roblox.com/games/76864623342260) | `76864623342260` | none |

Every hub also needs `getgenv`, `loadstring` and `game:HttpGet`.

## Keys

| Key | Action | Games |
| --- | --- | --- |
| `Ctrl+U` | show / hide window | all |
| `Ctrl+H` | show / hide HUD | Dance Now, Cursed Blade |
| `Ctrl+J` | reset layout | Dance Now, Cursed Blade |

## Files

| Path | Purpose |
| --- | --- |
| `loader.luau` | place check, splash, UI injection, runs the game file |
| `ui/init.luau` | shared window, mobile section menu, About layout |
| `games/*.luau` | one hub per game |

A game file can be run directly, but `loader.luau` is the supported entry.

## Notes

- Re-running the loader replaces the previous build for that game. Unload is best effort; hooks inside the game's own scripts can live until the client reconnects.
- Desktop keeps the tab bar. Small screens get a `Sections:` dropdown and no close button.
- Hubs only read or call what the game already exposes. No trading, gifting, or other account changes.
