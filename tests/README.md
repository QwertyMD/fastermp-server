# Tests

## Offline

```sh
pip install lupa
python3 tests/run_heist_harness.py
```

Runs the scripts against a mock of the FasterMP API: the whole heist, the
character choice and the pistol. It can't show how anything looks or feels in
the game.

## In the game (two players)

- [ ] The server starts with no config errors; `resources` lists `heist`,
      `qwerty-core`, `weapons` and the stock resources.
- [ ] A player without a name is asked for one; two can't have the same.
- [ ] A new player gets the character page; picking one changes them on both
      screens. Rejoining brings the character back without asking.
- [ ] Everyone has the pistol in the weapon wheel, also after dying and after
      `/character`. It refills when empty.
- [ ] No cash display; ATMs and shops do nothing.
- [ ] A story-mode join is kicked.
- [ ] Admin marks a bank; a non-admin can't. It is still there after a restart.
- [ ] Heist with two: start, join, crack, loot, escape. The vault can be
      reached and the stars come.
- [ ] Heist where one player dies: the other can still finish.
