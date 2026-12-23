# Qwerty's FasterMP server

A small private free-roam server: pick a name, choose who you are, and rob
banks with friends, quietly or not. No money to manage. This repo is public;
the game server itself stays private-by-invite (`who = "friends"`).

Upstream: https://github.com/traidy2222/FasterMP

This repo is **not** a fork of FasterMP. It stores only this server's
customization: `server.toml` plus resources under `resources/`. The server
program itself comes from upstream releases and updates separately.

## What you get

- **Heists that go the way you play them.** Scout a bank, plan it on a board,
  do prep jobs, then go in quiet, in uniform or loud. Staff, guards, alarms
  and the vault are different each time. See [docs/HEIST.md](docs/HEIST.md).
- **Police only when somebody calls them.** A teller, a customer, an alarm or
  a passer-by. Stop the call and nobody comes.
- **Store robberies** without a plan: walk in and aim at the clerk.
- **Name and character.** FasterMP asks for a unique name. The characters then
  stand around you in the game and you pick the one you see. `/character`
  opens it again.
- **Our own HUD**: health, weapon, stars and the job, hidden when there is
  nothing to show.
- **Planning board on F3** (LB + D-pad left), also as the app "Crew" in the
  game's phone.
- **Keyboard and controller** everywhere: every screen can be used with either,
  and shows the buttons of the one in your hands.
- **A city that talks**: police radio, news after a big job, tips about cash
  deliveries.
- **One pistol each**, refilled when it runs dry. Free roam only.
- **No money**: what you take is the score of that job. No wallet, no shops.

An admin marks the banks and stores in the game with `/heistadmin`, because
upstream publishes no coordinates.

## Layout

```text
server.toml                    visibility, world, names, access, listing
resources/heist/               heists, stores, planning board (free-roam enforcement too)
resources/qwerty-core/         welcome, characters, health and weapon HUD, rules
resources/weapons/             the pistol; replaces the stock `weapons` resource
docs/HEIST.md                  how a heist works, admin bank setup
docs/REMOTE_PLAY.md            playing with friends on other networks
scripts/install.ps1            install into an existing server folder (Windows)
scripts/install.sh             install into an existing server folder (Linux/macOS)
tests/                         offline harness and manual test checklist
```

## Install into an existing server

You need a FasterMP server folder first: download `sixm-server-p<N>.zip`
from the [upstream releases](https://github.com/traidy2222/FasterMP/releases/latest)
and unzip it.

**Fresh server — order matters.** This repo's `server.toml` sets
`empty_world = true`, and an empty-world server skips installing the
bundled default resources (`chat`, `car`, `voice`, ...). So on a brand-new
server folder:

1. Run `start.bat` once with the generated default `server.toml`, pick a
   name, let it finish starting, then stop it. That first run installs
   the stock resources and creates `admins.txt` and the identity files
   `sixm-server.key` / `sixm-server.cert`.
2. Only then run the installer below to copy in this repo's `server.toml`
   and resources.

Copying this repo's config in before that first run leaves the server
without its stock resources. An existing, already-initialized server
(stock resources present) can run the installer directly.

Run the installer from this repo, pointing it at the server folder:

```powershell
# Windows PowerShell
.\scripts\install.ps1 "C:\path\to\sixm-server"
```

```sh
# Linux / macOS
./scripts/install.sh /path/to/sixm-server
```

The installer:

- refuses to run unless the target looks like a FasterMP server folder
  (contains `sixm-server.exe`, `sixm-server`, `start.bat` or `server.toml`);
  pass `-Force` / `--force` to override;
- makes a timestamped backup inside the target folder
  (`.fastermp-backup-YYYYMMDD-HHMMSS/`) of the `server.toml` and the
  resource folders it replaces, the stock `weapons` among them;
- copies this repo's `server.toml` and its three resources into the target,
  and keeps what they saved (`store.json`: your marked banks);
- never touches `sixm-server.key`, `sixm-server.cert`, `admins.txt`,
  bans, or any other stock resource (`chat`, `car`, `voice`, ...).

After installing:

1. Start the server (`start.bat`, or `./sixm-server` on Linux).
2. In the server console, confirm the resources loaded: `resources`.
   If a folder was added while the server was already running, use
   `refresh`, then `start` each one.
3. Join once yourself in **Free Roam** (F8 server list for local play, or
   the invite flow in [docs/REMOTE_PLAY.md](docs/REMOTE_PLAY.md)).
4. Make yourself admin from the server console:

   ```text
   players
   admin add #1
   admin list
   ```

   Use your own player number from `players`, not always `#1`.
5. Mark a bank (admin): stand at its front door and type `/heistadmin`. The
   panel lists every spot it needs; see [docs/HEIST.md](docs/HEIST.md).
   Banks marked with the first version keep their door and vault.
6. Press F3 (LB + D-pad left) for the planning board.

## Customize

Edit, then restart the server unless noted otherwise.

| Want | Edit |
| --- | --- |
| Private / public | `who` in `server.toml`: `"home"`, `"friends"`, `"everyone"` |
| Server name, description, tags | `[list]` in `server.toml` |
| Player limit | `max_players` |
| Welcome chat line | `welcome` (`{name}` = player name) |
| Time, clock speed, weather | `time`, `minute_ms`, `weather` |
| Traffic, pedestrians, police | `traffic`, `people`, `ambient`, `cops`, `wanted`, `max_wanted` |
| Admin tag | `[admin_tag]` |
| F9 console tool access | `[console]` (`"all"`, `"admin"`, `"off"`) |
| Characters to choose from | `resources/qwerty-core/characters.luau`, then `restart qwerty-core` |
| Pistol rounds | `resources/weapons/client.luau`, then `restart weapons` |
| Heist times, money, stars, guards | `resources/heist/config.luau`, then `restart heist` |
| Rules text, server info | `resources/qwerty-core/server.luau`, then `restart qwerty-core` |
| Stock menus that are switched off (F3 menu, races, crews, ...) | `QUIET` in `resources/qwerty-core/server.luau` |
| Turn another stock resource off | `autostart = false` in that resource's `resource.toml` |

Runtime console changes, no restart: `who friends`, `invite`, `players`,
`time 18:30`, `weather rain`, `ambient off`, `traffic 0.5`, `people 0.8`,
`wanted off`, `resources`, `refresh`, `start <name>`, `restart <name>`,
`stop <name>`.

## Playing with friends far away

Yes — different house, different network, different city. With
`who = "friends"`, type `invite` in the server console and send the line it
shows (for example `connect <invite-code>`); your friend types it into the
F9 console in game. No router setup is needed in most cases: the server
asks the router to open its port (UPnP) and, where that fails, FasterMP's
introducer helps both sides connect directly. Strict NAT / CGNAT fixes,
UDP 30120, tunnels and VPS notes are in
[docs/REMOTE_PLAY.md](docs/REMOTE_PLAY.md). The host PC must stay on while
people play.

## Never commit

`sixm-server.key`, `sixm-server.cert`, `admins.txt`, `permissions.txt`,
`bans.json`, `whitelist*.json`, the character-name registry (back it up), resource
`store.json` files, databases, logs, or the server binary. `.gitignore`
covers these; check `git status` before every commit anyway. Back up the
`.key` and `.cert` separately — they are the server's identity, and the
invite code stays the same only while you keep them.

## Testing status

`python3 tests/run_heist_harness.py` checks the scripts offline against a
mock of the FasterMP API. This version has not been played in the game yet, and
it uses some parts of FasterMP that upstream marks as not checked in the game
(guards that fight, reading doors, photos of the screen). Work through [tests/README.md](tests/README.md)
before inviting everyone.

## Upstream docs

- Hosting: https://github.com/traidy2222/FasterMP/blob/main/apps/sixm-server/HOSTING.md
- Every `server.toml` setting: https://github.com/traidy2222/FasterMP/blob/main/docs/hosting/server-toml.md
- First resource: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/README.md
- Script reference: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/reference.md
- Recipes: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/recipes.md
