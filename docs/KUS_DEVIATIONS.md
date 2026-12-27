# Where this server differs from Kus's repo

`master` is an exact copy of [kus/cs2-modded-server](https://github.com/kus/cs2-modded-server). Changes to **Kus's own files**
live in `custom_files/game/`, so `game/` stays Kus's and his updates merge cleanly. The deploy uploads `custom_files/game`
over `game` (`bisect/bisect.ps1`, `Sync-CustomFiles`), so the server runs our version.

`custom_files` is **git-ignored** (it holds admins and database settings), so this file is the record of what's in it and why.
Keep a copy of `custom_files` somewhere safe.

To see one change: compare `custom_files/game/csgo/<file>` with `git show master:game/csgo/<file>`.

## Possible pull requests to Kus

| Change | Files (in `custom_files/game/csgo/cfg/`) | Notes |
| --- | --- | --- |
| **Remove needless `sv_cheats 1` ... `sv_cheats 0` wrappers.** The ConVars inside aren't cheat-protected, and a cheat ConVar set that way doesn't stay set anyway: CS2 resets cheat ConVars when `sv_cheats` goes back to 0. | `1v1_settings`, `Casual-1.6_settings`, `aim_settings`, `awp_settings`, `battle_settings`, `br_settings`, `comp_settings`, `ctf_settings`, `deathmatch_settings`, `executes_settings`, `hns_settings`, `minigames_settings`, `oitc_settings`, `prefire_settings`, `retake_settings`, `rush_settings`, `scoutzknivez_settings`, `soccer_settings`, the `valve-*_settings`, `wingman_settings`, and `settings/disable_bhop`, `disable_dice`, `disable_fun`, `disable_map_voting`, `disable_warcraft`, `disable_weapon_speed` (the `enable_` ones are below) | Kept as they were: `MatchZy/prac.cfg`, `MatchZy/warmup.cfg`, `practice_settings.cfg` (they need cheats). |
| **SharpTimer 0.4.2 needs cs2-tags; ST-Fixes 1.0.5 is broken.** cs2-tags (`plugins/disabled/cs2-tags`) loads just before SharpTimer, and ST-Fixes is removed (plugin, `gamedata/cssharpfixes.json`, its load and unload lines): 1.0.5 calls `CBaseEntity.Speed`, which CounterStrikeSharp 1.0.379 removed, and unloading it crashed the server. | `bhop.cfg`, `course.cfg`, `kz.cfg`, `surf.cfg`, `unload_plugins.cfg` (unloads "Tags"), `plugins.yaml` | Goes with the plugin updates in `plugins.yaml`. |
| **`unload_plugins.cfg`: Deathmatch's name.** The plugin's name is "Deathmatch", not "Deathmatch Core", so it was never unloaded. | `unload_plugins.cfg` | Bug fix. |
| **`45.cfg` runs `custom_45.cfg`**, not `custom_comp.cfg`. | `45.cfg` | Bug fix. |
| **FixRandomSpawn: reload, not load.** It only finds the game rules on a reload or map start; disabling unloads it. | `settings/enable_random_spawns.cfg`, `settings/disable_random_spawns.cfg` | Bug fix. |
| **Practice mode starts by itself.** MatchZy's `config.cfg` sets `matchzy_autostart_mode 1` when it loads, after `practice.cfg`'s 2, so practice never started. GameModeManager runs `prac_settings.cfg` half a second after a practice map starts; it sets 2 there. | `prac_settings.cfg` | Ours (not in Kus's repo). |

## GameModeManager 2.x, for Kus only if he moves to it

| Change | Files | Notes |
| --- | --- | --- |
| **Map votes are GG1MapChooser's.** RockTheVote's `css_rtv_*` become `css_mapvote_*` and `ggmc_*`. | `server.cfg`, `bhop_settings`, `course_settings`, `deathrun_settings`, `gg_settings`, `kz_settings`, `surf_settings`, `gungame/gungame.gameend.cfg`, `gungame/gungame.mapvote.cfg` | Needs GameModeManager 2 and GG1MapChooser. |
| **Setting headers** (`// name:`, `// group:`, `// conflicts:` ...) so the settings menus show a name and a group. Also without the sv_cheats wrappers. | `settings/enable_bhop`, `enable_course`, `enable_course_settings`, `enable_custom_player_models`, `enable_dice`, `enable_fun`, `enable_one_round`, `enable_random_spawns`, `enable_revive`, `enable_scoutz`, `enable_surf`, `enable_teleport_kill`, `enable_warcraft`, `enable_weapon_speed` | Comments: harmless for GameModeManager 1. |

`GameModeManager.json` (in `game/`) hides `course`, `course_settings`, `surf` and `scoutz` from the settings menus
(`Settings.Hidden`): they're modes, not settings.

## This server only (not for Kus)

- `custom_*.cfg`: our per-mode settings (server name and so on).
- `addons/counterstrikesharp/plugins/CS2AnnouncementBroadcaster/cfg/messages.json`: the server's own join adverts and
  `!serverhelp`. They name only player commands (`!game`, `!rtv`, `!nominate`, `!changemap`, `!changemode`), not admin ones
  like `!modes`/`!maps`. Same `CS2AB_flag_1` numbers as Kus's; red `[Server]` prefix, its own welcome, commands
  and the mode name in gold. Every `custom_<mode>.cfg` also sets the mode's `CS2AB_flag_1`: Kus sets it only in the mode cfg, which runs on a
  mode change, so after a server restart no advert showed. Regenerate with `py custom_files/tools/gen-adverts.py <that path>` rather than hand-editing.
- Movement (sources are in each file's comments): `settings/surf_on.cfg` matches another surf server that feels
  smooth, read from its client console on 2026-12-25 (air accelerate 800, max velocity 5000, max speed 320, ladder 0.78,
  air max wishspeed 43.55;
  Kus's was 800/4500, and the skill-surf standard we used before is 150/3500, kept in the file's comments), `settings/bhop_on.cfg` is bhop-timer movement (1000, uncapped; Kus's kept KZ's
  100/2000), `settings/kz_on.cfg` is CS2KZ Classic (also used by Course).
- `SharpTimer/MapData/MapExecs/surf_.cfg` and `bhop_.cfg`: only SharpTimer's own settings, then `exec` the movement file
  above. The start speed cap (main and bonus) is 400 on surf; the others keep SharpTimer's 320. SharpTimer's copies set different movement at map start, and turned Valve's map vote back on and added a bot.
  `vnl_.cfg` keeps vanilla movement but drops its team names ("SHARPTIMER", "X.COM/DEAFPS_"), map vote and bot.
- `SharpTimer/config.cfg`: everyone is in SharpTimer's Custom mode and its other modes are off. SharpTimer 0.4 writes its
  mode's air accelerate, accelerate, air max wishspeed and friction over the server's on every player input (Standard is
  150/10/30/5.2), so the movement files above never fully applied. They now set `sharptimer_mode_custom_*` to the same
  values. Times are kept per mode, so times from before 2026-12-26 are on the Standard board.
- `warmup/dm.cfg` (full copy of Kus's, GameModeManager's default warmup): free-for-all as Kus has it; everyone spawns with an AK-47 or M4A4 and can
  buy all warmup (`mp_buytime 9999`). It runs on the mode's own map, where buying stops 20 s into the round, so players
  and bots who respawned later had only a knife and pistol. `server.cfg` now sets `mp_t_default_primary` and
  `mp_ct_default_primary` to "" so a warmup's gun (dm, scoutz_only, awp_only) doesn't carry into the mode; modes that
  give a primary set it in their `_settings.cfg`, which runs after `server.cfg`.
- Casual uses that warmup: `custom_casual.cfg` runs `css_warmupmode "Deathmatch"`, and GameModeManager's config has
  `Warmup.PerMap` true, so the schedule is cleared at every map change and only modes whose cfg asks get one. Without
  it casual ran CS2's plain warmup, where bots that respawn after the 20 s buy time can't buy and carry a knife.
  An admin's `!warmup` schedule now lasts one map.
- `casual_settings.cfg` runs `settings/bots_buy.cfg` (Kus's buying bot tree), which Kus gives comp and most buy modes but
  not casual, so casual bots never bought.
  It also sets `mp_weapons_allow_typecount -1`: casual's limit of 2 of a weapon per team left later bots unable to buy
  ("Unable to buy after multiple attempts"), running with a knife.
- `custom_all.cfg` resets `mp_teamname_1`/`_2` to the default names on every map. It also unloads MutualScoringPlayers at every map
  start: Kus's mode cfgs load it on most modes, and it posts a head-to-head line on every kill.
- `surf.cfg`, `bhop.cfg`, `kz.cfg`, `course.cfg`: `meta load` MovementUnlocker (all four). Kus only loaded it from the
  "Surf" setting (`settings/enable_surf.cfg`), so surf mode ran without it. GameModeManager runs a mode's cfg right
  before the map change, which loading it needs; `unload_plugins.cfg` unloads it for every other mode. After a server
  restart a plain map change does not run the mode cfg, so if `meta list` doesn't show it, pick the mode again.
- Rampbug fix (trial, December 2026): GameFixes_s2m v1.0.11 on Source2Mod v1.0.79, both checked against their release
  sha256, in `custom_files/game/csgo/addons/source2mod/` plus `addons/metamod/source2mod.vdf` (the 202 MB `source2mod.so`
  is over GitHub's 100 MB limit, so it can't go in `game/`). Source2Mod refuses a late `meta load`, so it loads on every
  mode. `configs/game_fixes/game_fixes.json` turns on only `rampbug`, with
  `tryplayermove_override` true (off as shipped; it corrects the player's position and speed during a rampbug, which is
  what the surf server we matched does with ModSharp's RampFix), and lists the other 14 fixes as off (a missing one
  defaults to on); it is plain JSON, because a first try with `//` comments may not have been read, which would have run
  every fix, including `slow_animation`'s time-scale changes (players got random speed bursts). `configs/core.json`
  moves Source2Mod's chat triggers to `~` and `^` (it swallows silent-trigger messages, which would break
  CounterStrikeSharp's `/` commands) and turns off its cvar unlock and crash handler. Kus's CS2Fixes-RampbugFix and
  STFixes are removed from `game/` and `plugins.yaml`; GameFixes_mm (archived) didn't load. Check with `meta list` and
  `s2m list`; remove `addons/metamod/source2mod.vdf` on the server to turn it off.
- `cs2-tags/config.toml` (SharpTimer's tag plugin): no default `[Player]` chat tag, so a rank shows as one tag, not
  "[Player] [Master]". The file name is a guess from the plugin's layout: if the server made its own under
  `configs/plugins/cs2-tags/` with another name, copy these values into that one.
- QuakeSounds loads only on Deathmatch, Deathmatch (Valve), Deathmatch FFA, Gun Game and Arms Race, from their
  `custom_<mode>.cfg`. Kus's shared `settings/quake_sounds.cfg` (load line commented out) stays off, because 26 modes
  run it, comp included. Their adverts mention `!qs`. Kus's `valve-deathmatch.cfg` runs `custom_deathmatch-valve.cfg`,
  which doesn't exist; its `_settings.cfg` runs the right `custom_valve-deathmatch.cfg` at map start, so it still applies.
- **Quieter chat, one brand.** General messages (GameModeManager, SimpleAdmin, store credits, join adverts) start with a red `[Server]`;
  features use a red tag of their own: `[Timer]`, `[Ranks]`, `[Skins]`, `[VIP]`, `[Vote]`, `[Match]`, `[Retakes]`, `[Arenas]`; gold is only for commands and key values.
  GameModeManager keeps `[GMM]`, `[Timeleft]` and `[Timelimit]` in its own files: `custom_files/tools/server-tag.ps1`
  writes this server's copies of its language files (red `[Server]`, gold names and values), and `bisect/bisect.ps1` runs it before each upload so they match the
  GameModeManager version being deployed.
  - `SharpTimer/config.cfg`: timed adverts, record adverts and join/leave messages off (start speed stays: it's only
    for the runner). Its prefix is set with the chat colours below.
  - `MatchZy/config.cfg`: red prefix `[Match]`, ready/pause reminders every 30 s instead of 13.
  - `cs2-store/config.toml`: credits every 10 minutes at 10× the amount (was every minute, so the same rate with a tenth
    of the messages). Kill credits stay at Kus's values (one chat line per kill). Prefix `Tag` is red `[Server]`. No default player
    models: the store put them on 0.1 s after every spawn, over players' own agents, and undid SharpTimer's hidden legs. Agents bought
    in the store do the same, so `surf_settings.cfg` runs GameModeManager's `css_store_hidelegs true` (2.7.0).
  - `MatchZy/live_override.cfg` and `live_wingman_override.cfg`: `bot_quota 0` and `bot_kick` once a match is live
    (Kus filled empty slots with 10 or 4 bots).
  - `K4-System/k4-system.jsonc` (lowercase: K4 reads only that name, and Linux paths are case-sensitive): one points message per round (`round-summary`), no round-start `!k4` hint.
    No ranks on the scoreboard: `scoreboard.rank-display` is `Disabled` and `tags.top-placement` is off (admin tags stay).
  - `SharpTimer/config.cfg`: `sharptimer_display_rank_tags_scoreboard false`, so K4 and SharpTimer no longer both write
    clan tags; SharpTimer's rank still shows in chat on timer modes.
  - `QuakeSounds/QuakeSounds.json` (no streak lines in chat; sound and centre text stay) and
    `GG1MapChooser/GG1MapChooser.json` (doesn't print each player's vote): full copies of `game/`'s, so a later change
    to those files in `game/` must be made here too.
- `cs2-store/cs2-store.json`: the store sells cosmetics only, under 8 tabs (Agents, Trails, Tracers, Grenades, Player
  Colour, Pets, Name & Tag, Admin). Kus's copy is cs2-store's example: weapon buys, godmode, speed, gravity, health,
  respawn and the other gameplay perks are gone, and so is the example's SteamID flag (Admin is `@css/root` only).
  Prices assume about 600 credits an hour.
- **Chat colours.** Every plugin's chat text follows one scheme: white text; red for tags; gold for commands and key values (names,
  maps, times, amounts); green for something good (gain, heal, ready, on); red for something bad (damage, loss, error, off).
  `custom_files/tools/recolor-chat.py` writes them from Kus's `game/` files into `plugins/<plugin>/lang/*.json` (full
  copies, every language) and, for K4, `configs/plugins/K4-System/lang/*.json` (changed keys only; K4 merges them).
  **After any plugin update, run `py -I custom_files/tools/recolor-chat.py` again**; a new plugin with a lang folder goes
  in its `PLUGINS` table. GameModeManager is left out: it is ours, so its colours belong in its own lang files, not server copies (its prefixes stay red).
- `admins.json`, `admin_groups.json`, `MatchZy/database.json`, `SharpTimer/*Config.json`, CS2-SimpleAdmin, PlayerModelChanger,
  Deathmatch, K4-Arenas, MenuManagerCore, PlayerSettings and K4ryuuDamageInfo configs: admins and database settings.
- `multiaddonmanager/multiaddonmanager.cfg`: the Workshop addons the server mounts.
- `sv_server_graphic1.png`, `sv_server_graphic2.png`.

## In `game/` itself

These stay in `game/`, because an override can only add or replace a file, or because something else installs them:

- **Plugin files and their configs** are `plugins.yaml`'s (`cfg/SharpTimer/`, `cfg/GGMCmaps*.json`, plugin folders). The
  checker installs them; a sync with Kus keeps ours.
- **GameModeManager's own settings, actions and warmups** come from its release (`settings/`, `actions/`, `warmup/`).
- **Removed or renamed:**
  - `settings/enable_random_skills.cfg` and `disable_random_skills.cfg` became `enable_random_round.cfg` and `disable_random_round.cfg`.
  - `settings/enable_spectator_list.cfg` and `disable_spectator_list.cfg` are removed with SpectatorList, which was broken.
  - `SharpTimer/MapData/surf_hearth.json` is removed, from the SharpTimer update.

- `QuakeSounds/QuakeSounds.json`: no chat line per kill streak (the centre text stays). 26.08.1 reads it from a
  `"messages"` block; Kus's file has the old top-level keys, which it ignores, so both are set.
