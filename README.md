# Qwerty's FasterMP server

A small private free-roam server: pick a name, pick a character, get a
pistol, rob banks with friends. No money. This repo is public; the game
server itself stays private-by-invite (`who = "friends"`).

Upstream: https://github.com/traidy2222/FasterMP

This repo is **not** a fork of FasterMP. It stores only this server's
customization: `server.toml` plus resources under `resources/`. The server
program itself comes from upstream releases and updates separately.

## What you get

- **Name** — `first_join = true`: FasterMP asks each player for a unique
  name before they join. It shows over their head and in chat.
- **Character** — new players choose one of eight on a page when they first
  join. `/character` opens it again. FasterMP's stock `save` resource brings
  the character back at the next join.
- **Pistol** — everyone carries one, with 60 rounds and a refill when it runs
  dry. The server hands out no other weapon.
- **Free roam only** — story-mode joins are kicked.
- **Bank heists** — press E at a bank, crack the vault, grab the loot,
  escape. See [docs/HEIST.md](docs/HEIST.md).
- **No money** — no economy and no payouts; the game's cash display, ATMs
  and shops are switched off.

An admin marks the banks in game with `/heistbank`, because upstream
publishes no bank coordinates.

## Layout

```text
server.toml                    visibility, world, names, access, listing
resources/heist/               bank heists (free-roam enforcement too)
resources/qwerty-core/         welcome, character page, /serverinfo, /serverrules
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
- copies this repo's `server.toml` and its three resources into the target;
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
5. Mark a bank (admin): stand at its entrance and type
   `/heistbank create <name>`, then stand at the vault or counter and type
   `/heistbank vault <name>`.
6. Press E at the entrance to rob it.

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
| Heist timers, distances, stars | `resources/heist/config.luau`, then `restart heist` |
| Rules text, server info | `resources/qwerty-core/server.luau`, then `restart qwerty-core` |
| Turn a stock resource off | `autostart = false` in that resource's `resource.toml` |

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
mock of the FasterMP API. Nothing has been played in the game yet: it needs a
run on a real server with at least two players. Work through [tests/README.md](tests/README.md)
before inviting everyone.

## Upstream docs

- Hosting: https://github.com/traidy2222/FasterMP/blob/main/apps/sixm-server/HOSTING.md
- Every `server.toml` setting: https://github.com/traidy2222/FasterMP/blob/main/docs/hosting/server-toml.md
- First resource: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/README.md
- Script reference: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/reference.md
- Recipes: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/recipes.md
