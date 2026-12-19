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

The loader checks `game.PlaceId`, then `game.GameId` for multi-place games. Other experiences open Universal. The shared UI plays one transparent 10-second intro.

## Games

| Game | Place ID | Extra |
| :--- | :---: | :--- |
| [Dance Now!](https://www.roblox.com/games/101348054552567) | `101348054552567` | `filtergc`, `debug.getupvalues` |
| [Blade Ball](https://www.roblox.com/games/15234596844) | `15234596844` | `VirtualInputManager` |
| [My Anime Mine](https://www.roblox.com/games/79389059854988) | `79389059854988` | none |
| [Evade](https://www.roblox.com/games/9872472334) | `9872472334`<br>`10324347967` | `debug.getupvalue` |
| [Cursed Blade](https://www.roblox.com/games/76864623342260) | `76864623342260` | none |
| [Death Ball](https://www.roblox.com/games/15002061926) | `15002061926`<br>`71000936793663` | none |
| [Demonology](https://www.roblox.com/games/18199615050) | `18199615050` | none |
| [Snipe For Animals](https://www.roblox.com/games/134649509355224) | `134649509355224` | none |
| [Violence District](https://www.roblox.com/games/93978595733734) | `93978595733734` | none |
| Universal | Other places | none |

Every hub also needs `getgenv`, `loadstring` and `game:HttpGet`.

## Keys

| Key | Action | Games |
| --- | --- | --- |
| `Ctrl+U` or `RightShift` (default) | show / hide window | all |
| `Ctrl+K` | search while the window is open | all |

Drag a HUD by its header and use `−` to fold it. **Settings → Interface → Reset Position** resets the window and HUD. Dance Now! and Cursed Blade have **Show Mini HUD**; Demonology has **Show Top Detector HUD**.

In Evade, select a loadout slot before choosing an emote to assign it. Select the same slot again to cancel. With no slot selected, choosing an emote starts playback.

## Files

| Path | Purpose |
| --- | --- |
| `loader.luau` | game detection, shared library and module loading |
| `ui/lib.luau` | intro, window, settings, notifications and HUDs |
| `games/*.luau` | one hub per game |
| `tests/gui/` | isolated preview with sample data and separate preferences |

A game file can be run directly, but `loader.luau` is the supported entry.

## Notes

- Re-running the loader replaces the previous build for that game. Unload is best effort; hooks inside the game's own scripts can live until the client reconnects.
- Narrow screens use a navigation drawer. Appearance and interface preferences are shared in `NSMW_UI/preferences.json`. Game controls and favorites stay in each game's config.
- Icons: [Font Awesome Free 7.3.1](https://fontawesome.com/) by Fonticons, Inc. ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). Solid and Brands SVGs are rasterized, packed into a sprite and tinted at runtime.
- My Anime Mine: Mine, Crew and Alerts share an ore/min meter that works with auto mine off. Collection shows the top 10 character stacks by game rank or sell value.
- Hubs only read or call what the game already exposes. No trading, gifting, or other account changes.
- Death Ball: auto parry fires the game's own Deflect input when the ball is predicted to reach you; timing uses the live ball part, the game's target highlight, and its deflect cooldown/block settings. Config saves to `nsmw_deathball.luau`.
