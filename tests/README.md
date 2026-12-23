# Tests

## Offline

```sh
pip install lupa
python3 tests/run_heist_harness.py
```

Plays whole heists against a mock of the FasterMP API (`mock.lua`): scouting,
planning, prep jobs, quiet, loud and night jobs, calls that are stopped and
calls that are not, a store, and what each player's game does. It can't show
how anything looks or feels in the game.

## In the game (two players)

Start here, these depend on the game itself:

- [ ] `resources` lists `heist`, `qwerty-core`, `weapons`; `peds`, `crews`,
      `events`, `race`, `sprint` and `anime` are stopped.
- [ ] A new player sees the characters standing around them. The camera turns
      smoothly, and they become exactly the one they picked.
- [ ] Health, weapon and stars show once, not twice.
- [ ] Sounds play (a click on the board).
- [ ] F3 opens the board. Escape gives the mouse back.
- [ ] Controller: LB + D-pad left opens the board; stick, A, B, LB and RB work
      on it and on the character page. The symbols change with what you use.
- [ ] Controller: D-pad right and left do the actions on screen, and the game
      does nothing else with them meanwhile. LB + D-pad right still opens the chat.

Marking a place:

- [ ] A non-admin can't open `/heistadmin`.
- [ ] People stand on the floor and face the right way. Both players see them.
- [ ] The back door locks when a job starts, and opens with the keycard.
- [ ] Everything is still there after a restart.

A heist:

- [ ] Looking at the vault finds it, and its photo is on the board.
- [ ] Prep: contacts stand at their spots; the car can be stolen and parked.
- [ ] Quiet: no stars at any time when nobody calls.
- [ ] Gun out: a teller reaches for the alarm; aiming at them stops it.
- [ ] Loud: hands go up; a guard who fights can be hit three times.
- [ ] After a call: 25 seconds, then stars. They stay away until then.
- [ ] Uniforms go on at the start and your own clothes come back.
- [ ] Bagged and left always add up. One dies: the other picks up the bag.
- [ ] Night: the clock jumps, the guard walks, the panel stops the countdown.
- [ ] A store: aim at the clerk, empty the till, get away.
