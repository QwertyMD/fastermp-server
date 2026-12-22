# Bank heists

## Playing

1. Go to a bank (they are on the map) and press **E** at the entrance. The
   heist starts, everyone hears about it and the police come (3 stars).
2. Friends press **E** at the same entrance to join, up to 4 in all, until
   the loot is grabbed.
3. **Crack the vault:** stay at the vault for 30 seconds. One of you is
   enough; if nobody is there it pauses.
4. **Grab the loot:** stay there 20 more seconds.
5. **Escape:** everyone still in gets 250 m away and stays away 15 seconds.

There is no money: getting away is the win. Whoever dies, is busted or
disconnects is out, and the rest carry on. The heist fails when nobody is left
or time runs out (5 minutes for the vault, 10 for the escape). The bank can be
robbed again after 10 minutes. One heist runs at a time.

`/heist` lists the banks and which are ready. `/heist leave` quits.

## Admin: marking a bank

Upstream publishes no bank coordinates, so mark real places in game.

| Command | Effect |
| --- | --- |
| `/heistbank create <name>` | New bank; stand at the entrance |
| `/heistbank vault <name>` | Vault point; stand at the vault or counter |
| `/heistbank entrance <name>` | Move the entrance to where you stand |
| `/heistbank reset <name>` | Make it ready again now |
| `/heistbank delete <name>` | Delete it |

Until you set a vault, it is the entrance. That also works for a bank whose
inside can't be reached.

## Settings

All times, distances and the number of stars are in
`resources/heist/config.luau`. Edit, then `restart heist` in the server
console. Restarting ends a running heist.
