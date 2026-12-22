# Playing with friends far away

Yes: friends in another house, on another network, in another city can
join this server. That is normal FasterMP multiplayer. This server is
configured private (`who = "friends"` in `server.toml`), so friends join
by invite code instead of the public list.

## The normal way (invite code)

1. Start the server and type `invite` in the server console. It shows a
   line like `connect <invite-code>`.
2. Send that line to your friend (Discord, WhatsApp, whatever).
3. Your friend starts the game with FasterMP loaded, opens the **F9**
   console and types the `connect <invite-code>` line.
4. The first time, they need a name: F8, **Settings › General › Change
   name** (or `name <name>` in F9), 3-16 letters or digits. Without one the
   server refuses the join and says why.
5. They land on your server. Same for every friend; one code works for
   everyone you send it to.

Notes:

- The invite code stays the same while you keep the server's
  `sixm-server.key` / `sixm-server.cert` files, even if your home IP
  address changes. Back those files up; never share them.
- Anyone who has the code can join — there is no password. Send it only
  to people you want on the server. `who friends` means "not listed",
  not "locked".
- People on your own home network can also find the server locally
  under **F8**.

## Public alternative

Set `who = "everyone"` in `server.toml` (or type `who everyone` in the
running server) and the server appears on the public list: friends pick
it under **F8** in game. Anyone else can join too. For a personal heist
server, `friends` + invite code is the recommended default.

## How the connection works

A home router normally lets nobody in from outside. FasterMP handles
this by itself, two ways, and either is enough:

1. **UPnP** — the server asks your router to open its port, and closes
   it again when it stops (`open_port = true`).
2. **Introducer** — where the router won't, FasterMP's public service
   introduces each player to your server: both sides write to each
   other at the same moment and both routers let them through. The game
   then connects to your server **directly**; the public service
   carries none of the gameplay.

So in most homes there is nothing to configure: start the server, send
the invite, play.

Before inviting people, you can test reachability: stop the server and
run `sixm-server check`. It tests the port from outside and ends with
**Reachable from outside**, or **Not reachable** with the reason and
the exact fix.

## When a friend can't connect

Work through these in order:

1. **Windows Firewall** — when Windows asks about network access for
   the server, allow the network profile you host on.
2. **Strict NAT / shared address (CGNAT)** — some mobile and office
   ISPs put many homes behind one address; the introducer trick fails
   when both sides are strict. Fixes:
   - turn on **UPnP** in your router settings, or
   - forward **UDP** port **30120** (not TCP) to the host PC in your
     router, or
   - ask your ISP for a public IPv4 address.
3. **UDP tunnel** — if none of that works, a tunnel that supports UDP
   (for example playit.gg) can forward to `localhost:30120`. Put the
   endpoint it gives you in `server.toml`:

   ```toml
   [list]
   public = "example.com:12345"
   ```

   Use the tunnel's real host and port. With `public` set, the server
   stops asking the router for a mapping and skips the introducer,
   because it already has a reachable address.
4. **VPS hosting** — on a rented server there is no router: set
   `open_port = false`, let **UDP 30120** through the VPS firewall
   (and any provider panel firewall), and friends connect by invite or
   address as usual.

Also check the basics: same FasterMP protocol (see below), friend
joined in **Free Roam** (this server is `empty_world` and the heist
resource kicks story-mode joins), and the exact
refusal message they saw — upstream's player troubleshooting guide
covers the common ones:
https://github.com/traidy2222/FasterMP/blob/main/docs/players/troubleshooting.md

## Versions

Server and games must run the same FasterMP protocol (`p<N>` in the
download names). Within a protocol, everyone plays on the server's
build: a game on another build switches to the server's build by itself
and rejoins, which takes about a minute. So update the server when you
like; friends follow automatically at their next join. A friend who
turned updates off is told why they can't join.

## Practical notes

- **Host PC stays on.** The server is a program on your PC (or VPS).
  If it sleeps, shuts down or loses internet, everyone disconnects.
  Disable sleep while hosting.
- **Upload bandwidth matters.** The host sends the world to every
  player. A few friends on a normal home connection is fine; a full
  server plus streaming from the same PC is not.
- **Ping is distance.** Friends in the same country feel snappy;
  another continent means visible lag in cars and fights, heists
  included. Nothing in config fixes geography.
- **Voice** is proximity-based via the stock `voice` resource; no extra
  setup for remote friends.
- **Keep the invite code private.** It is the only door key a private
  server has. If it leaks, the fix is a new server identity
  (new `.key`/`.cert`), which changes the code — and loses the old
  server's identity with the list and players' games, so treat the
  code like a password from the start.
