<p align="center">
  <img src="https://files.catbox.moe/8pwr0b.png" alt="NSMW banner" width="100%">
</p>

# NSMW

Loader and hub scripts for a few Roblox games. One entry point, one shared
window, and per-game features.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/loader.luau"))()
```

## Games

| Game | Place ID | File |
| --- | --- | --- |
| Dance Now! | `101348054552567` | `games/dance.luau` |
| My Anime Mine | `79389059854988` | `games/anime.luau` |
| Evade | `9872472334`, `10324347967` | `games/evade.luau` |
| Cursed Blade | `76864623342260` | `games/cursed.luau` |

The loader reads `game.PlaceId` before anything else. If the place is not in
the table it sends a notification and stops; no hub code runs.

## Requirements

An executor that provides `getgenv`, `loadstring` and `game:HttpGet`.

Two hubs need extra functions:

- Dance Now: `filtergc` and `debug.getupvalues`
- Evade: `debug.getupvalue`

## Layout

```
loader.luau      entry point, place map, splash, shared UI injection
ui/init.luau     window shape, mobile section menu, About layout
games/           one file per game
```

Each game file can still be run directly, but `loader.luau` is the supported
entry point.

## Behaviour

- Re-running the loader replaces the previous build for that game. Unloading is
  best effort; game hooks that were installed inside the game's own scripts may
  stay until the client reconnects.
- The UI is one window per game. Desktop keeps the tab bar; phones and small
  viewports get a `Sections:` dropdown instead, and the window has no close
  button.
- `Ctrl+U` opens the window. Dance Now and Cursed Blade also bind `Ctrl+H` for
  the HUD and `Ctrl+J` to reset the layout.
- Features only read or call what the game already exposes. No trading, gifting
  or other account-state changes.

## Discord

<p align="center">
  <a href="https://discord.gg/nsmw">
    <img src="https://img.shields.io/badge/discord.gg%2Fnsmw-join-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Discord">
  </a>
</p>
