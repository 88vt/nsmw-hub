<p align="center">
  <img src="https://files.catbox.moe/8pwr0b.png" alt="natsumiworld (NSMW)" width="100%">
</p>

<h1 align="center">natsumiworld</h1>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-475569?style=flat-square" alt="MIT License"></a>
  <a href="#supported-games"><img src="https://img.shields.io/badge/games-12-475569?style=flat-square" alt="12 supported games"></a>
  <a href="https://luau.org/"><img src="https://img.shields.io/badge/Luau-475569?style=flat-square" alt="Luau"></a>
  <a href="https://discord.gg/nsmw"><img src="https://img.shields.io/badge/Discord-475569?style=flat-square&logo=discord&logoColor=white" alt="Discord"></a>
</p>

## Quick Start

**Requires:** `getgenv`, `loadstring`, and `game:HttpGet`.

Review the [loader](loader.luau) and [game module](#supported-games) before running code from `main`.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/loader.luau"))()
```

## Supported Games

The loader uses the universe ID (`game.GameId`) to load the same module across all places in an experience. Unlisted experiences open Universal.

| Game | Features | Module |
| --- | --- | --- |
| [Blade Ball](https://www.roblox.com/games/15234596844) | Parry, abilities, cosmetics, live stats | [bladeball](games/bladeball.luau) |
| [Build an AI](https://www.roblox.com/games/125668991074299) | Training HUD, auto buy queue, power alerts, upgrade planner | [buildanai](games/buildanai.luau) |
| [Cursed Blade](https://www.roblox.com/games/76864623342260) | Quests, gear, loot, inventory | [cursed](games/cursed.luau) |
| [Dance Now!](https://www.roblox.com/games/101348054552567) | Timing, grades, score tracking | [dance](games/dance.luau) |
| [Death Ball](https://www.roblox.com/games/15002061926) | Auto parry, live ball stats | [deathball](games/deathball.luau) |
| [Demonology](https://www.roblox.com/games/18199615050) | Ghost identification, wiki, detector HUD | [demonology](games/demonology.luau) |
| [Evade](https://www.roblox.com/games/9872472334) | Emote loadouts, carry animations, outfits, trackers | [evade](games/evade.luau) |
| [My Anime Mine](https://www.roblox.com/games/79389059854988) | Mining, crew, collection, alerts | [anime](games/anime.luau) |
| [RPG Incremental [ALPHA]](https://www.roblox.com/games/96028240754059) | Status HUD, auto train/farm, auto claims, progression, inventory, database, ESP, rewards | [rpgincremental](games/rpgincremental.luau) |
| [Snipe For Animals](https://www.roblox.com/games/134649509355224) | Auto snipe, upgrades, visuals | [snipeanimals](games/snipeanimals.luau) |
| [Tale of Cultivation](https://www.roblox.com/games/132149821832641) | Cultivation HUD, auto train, breakthroughs, quests, rewards, combat, ESP, teleports | [taleofcultivation](games/taleofcultivation.luau) |
| [Violence District](https://www.roblox.com/games/93978595733734) | Radar, survivor and killer tools, emotes | [violencedistrict](games/violencedistrict.luau) |
| Universal | Avatar, animations, camera, lighting | [universal](games/universal.luau) |

<details>
<summary>Additional requirements and place IDs</summary>

| Game | Additional APIs |
| --- | --- |
| Blade Ball | `VirtualInputManager` |
| Dance Now! | `filtergc`, `debug.getupvalues` |
| Evade | `debug.getupvalue` |

The game links above point to the main places. The loader also recognizes sub-places by universe ID, including [Evade `10324347967`](https://www.roblox.com/games/10324347967) and [Death Ball `71000936793663`](https://www.roblox.com/games/71000936793663).

</details>

<details>
<summary>Build an AI: training, power, and upgrades</summary>

- **AI Training** tracks up to 50 runs per session. Grades appear only when the game displays them. The estimated time to 100% can differ from the game's test countdown.
- **Dashboard → Training HUD** controls visibility and the keyboard shortcut. Under **HUD**, choose Minimal, Compact, or Detailed and adjust scale, opacity, accent, and position lock.
- **Dashboard → Power** and **Automation → Power Protection** use the game's site power attributes, with the HUD power text as fallback. Load and warnings are shown as a percentage of site capacity. `Unknown` means power or breaker data is unavailable. Zero compute alone does not confirm a trip; reset the breaker at the in-game panel.
- **Automation → Auto buy** places real shop orders for the selected component and quantity while keeping your cash reserve. Locked items stop the automation.
- **Automation → Order queue** buys up to 8 queued components in priority order, waits for cash on the top item, and saves queue progress between sessions. Finishing the queue or hitting a locked item stops it automatically.
  If the first component is unavailable, reload when the catalogue is ready or remove that entry. If an order is unconfirmed after a reload or connection error, check purchases, remove the first entry, and re-add only missing units. Restart the queue when ready. Saving progress across sessions requires Autosave.
- **Upgrades** and **Shopping list** use prices, wattage, and compute values you enter. The planner compares two components and checks the combined cost and power draw.

</details>

<details>
<summary>Game notes: Evade, My Anime Mine, and Death Ball</summary>

- **Evade:** Select a loadout slot, then choose an emote to assign it. Select the same slot again to cancel. With no slot selected, choosing an emote starts playback.
- **My Anime Mine:** Mine, Crew, and Alerts share an ore-per-minute meter that works with auto mine off. Collection ranks the top 10 character stacks by game rank or sell value.
- **Death Ball:** Auto parry uses the ball's position, target highlight, and deflect cooldown to estimate when to trigger Deflect.

</details>

## Controls

| Default shortcut | Action |
| --- | --- |
| `RightShift` or `Ctrl+U` | Show or hide the main window |
| `Ctrl+K` | Search while the window is open |
| `H` | Show or hide the Build an AI HUD |

On touchscreens, tap the floating button to open the window. Narrow screens use a navigation drawer.

### HUD Controls

Drag the header to move a HUD. Use `−` to collapse it and `+` to expand it.

| Game | Visibility setting |
| --- | --- |
| Build an AI | Dashboard → Training HUD → Show training HUD |
| Cursed Blade, Dance Now! | Show Mini HUD |
| Demonology | Show Top Detector HUD |
| RPG Incremental [ALPHA] | Home → HUD & Live Stats → Show Mini HUD |
| Tale of Cultivation | Cultivation → HUD & Live Stats → Show Mini HUD |

## Configuration

- **Density** adjusts the spacing between controls and groups.
- **Settings → Interface → Reset Position** restores the window and HUD positions.
- **Autosave** requires local file access. NSMW saves shared appearance and interface preferences in `NSMW_UI/preferences.json`. Each game keeps its controls and favorites in a separate file, such as `NSMW_UI/buildanai.json` or `nsmw_deathball.luau`.

## Development

```text
loader.luau     Game detection and module loading
ui/lib.luau     Shared window, controls, notifications, and HUDs
games/          Game modules and the Universal fallback
tests/gui/      Standalone UI preview with sample data
```

Run the shared UI and Build an AI checks from the repository root with the [Luau CLI](https://luau.org/):

```sh
luau ui/lib.luau games/buildanai.luau
```

These checks cover layout and calculation logic. They do not render the interface or run a Roblox session.

## Notes

Running the loader again replaces the current window. Some hooks can remain active until you reconnect.

## Credits & License

natsumiworld is licensed under the [MIT License](LICENSE).

Icons: [Font Awesome Free 7.3.1](https://fontawesome.com/) by Fonticons, Inc., licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). NSMW rasterizes the Solid and Brands SVGs, packs them into a sprite, and tints them at runtime.
