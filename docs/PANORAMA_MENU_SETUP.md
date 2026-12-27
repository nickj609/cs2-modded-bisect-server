# PanoramaMenuManager setup (server + client addon)

PanoramaMenuManager (PMM, `plugins/MenuManagerCore` + `shared/MenuManagerApi`) is in the repo and is deployed like any
other plugin. Its menus are drawn by **panorama files on the players' side**, which reach them through a Steam Workshop
addon loaded by **MultiAddonManager** (MAM). Until both of these are done, PMM loads on the server but players see empty
or no menus.

1. Have the client addon on the Workshop.
2. Turn MultiAddonManager on and add the addon's Workshop ID, through `custom_files` on the server.

GameModeManager 2.0+, PMM_GG1MapChooser and PMM_SimpleAdmin all draw on this same addon.

---

## 1. Client addon

GameModeManager's Workshop addon, [3831211166](https://steamcommunity.com/sharedfiles/filedetails/?id=3831211166), has the files of
PanoramaMenuManager, PMM_GG1MapChooser and PMM_SimpleAdmin. How to build, change and upload it is on GameModeManager's
[Workshop Addon](https://github.com/nickj609/GameModeManager/wiki/Workshop-Addon) page; everything for it is in that repo.

## 2. Turn on MultiAddonManager and load the addon

The repo keeps MAM **on**: its vdf is in `addons/metamod/`, where Metamod loads plugins from, so every server deployed
from this repo gets it.

To load the addon, append your Workshop ID to `mm_extra_addons` in `game/csgo/cfg/multiaddonmanager/multiaddonmanager.cfg`
(comma separated, keep the existing entry), then deploy:

```
mm_extra_addons 				"3461824328,<YOUR_ADDON_ID>"
```

`3461824328` is already in the repo's cfg (kus's Quake Sounds addon). Remove it only if you don't use Quake Sounds.

The server must be able to download Workshop items (it does already for workshop maps: Steam game server login
token `STEAM_ACCOUNT`).

## 3. Check it works

Server console (Bisect console):

| Command | Expect |
| --- | --- |
| `meta list` | `MultiAddonManager` listed |
| `mm_extra_addons` | your ID in the value |
| `css_plugins list` | `[FORK] MenuManager` loaded, no errors |

In game:

1. Connect: the client downloads the addon first (one extra reconnect is normal with MAM).
2. Type `!menu` in chat: the PMM settings menu opens as a panorama panel (mouse). Choose your menu type there.
3. Client console `snd_list_soundevents PMM` lists the sound events if you included them.

If `!menu` shows nothing or an empty frame:

- **Addon not loaded:** check `mm_extra_addons`, the item's visibility, and that the files are under
  `panorama/layout/custom_game/` and `panorama/styles/custom_game/` in the addon.
- **Old addon cached:** rejoin, or set `mm_addon_mount_download 1` temporarily.
- **Server log:** `addons/counterstrikesharp/logs/` for MenuManagerCore errors (database / SQLite: it keeps
  `runtimes/` for that).

## Server settings worth knowing

`game/csgo/addons/counterstrikesharp/configs/plugins/MenuManagerCore/MenuManagerCore.json` (added once, then yours:
the updater never overwrites it). To change it on one server only, override it through `custom_files` like the cfg above.

| Key | Meaning |
| --- | --- |
| `DefaultMenu` | `PanoramaMenu` (mouse) or `PanoramaWasdMenu`; players can change theirs with `!menu` |
| `PanoramaPosition` | empty = centre, `left`, `right` |
| `MenuSettingsCommand` | chat commands that open the settings (`!menu`, `!menus`) |
| `PrecacheResources` | add `"soundevents/soundevents_addon.vsndevts"` if your addon has the PMM sounds |
| `CS2MenuManagerCompat` | `true`: the core writes `shared/CS2MenuManager/CS2MenuManager.dll` on start (for plugins made for schwarper's CS2MenuManager). Don't install schwarper's CS2MenuManager. |

## Notes for this repo

- `plugins.yaml` pins PMM (`pin: true`): the Harmony bridges are built against specific PMM versions. Upgrade on
  purpose with `scripts/Update-Plugins.ps1 -Component PanoramaMenuManager`, together with the bridges.
- The PMM release also ships empty `PlayerSettings` / `PlayerSettingsApi` / `AnyBaseLib` stubs. They are deliberately
  **not** installed: SpectatorList uses the real PlayerSettings API.
