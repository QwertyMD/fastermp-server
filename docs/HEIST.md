# Heists

## Playing

**F3** opens the planning board (or the app "Crew" in the phone, or **E** at a
bank's front door). There you see every bank and store, who is planning what,
and the button to plan a job or join a crew. Up to four in a crew.

### Buttons

| | Keyboard | Controller |
| --- | --- | --- |
| Planning board | F3 | LB + D-pad left |
| First action on screen | E | D-pad right |
| Second action on screen | G | D-pad left |
| Move on the board | Arrow keys or mouse | Left stick or D-pad |
| Select, close | Enter, Esc | A, B |
| Next bank or store | Q and E | LB and RB |
| Chat, for commands | T | LB + D-pad right |

The screen shows the right buttons by itself. While an action is on screen, its
D-pad button does that and nothing else in the game. "Change character" and,
for admins, "Mark places" are at the bottom of the board, so a controller needs
no commands.

### 1. Scout

Go in as a customer and look at things from close by for a moment: the vault,
the security panel, the back door, staff, guards, cameras, the phone box
outside. Each find is drawn on the board, with a photo of what you saw and what
it tells you about today: a time lock, a silent alarm, how many guards. It is
faster with the phone's camera out. What nobody found stays unknown.

### 2. Plan

| Choice | What it changes |
| --- | --- |
| Quiet, in uniform, loud | What makes staff suspicious, and whether guards are caught off guard |
| Front or back door | Past everyone, or straight to the staff area. The back door has to be found first |
| Day or night | Open doors and staff, or locked doors, an armed alarm and a guard on a round |
| Where the bags go | The safehouse or a drop-off |
| Your part | Hacker, lookout, driver or muscle. Each helps the whole crew |

The steps under the plan say what you are going to do. The line below the choices
explains the word you are on.

### 3. Prepare

Up to three prep jobs, marked on the map: a keycard, a hacking device, a heavy
drill, uniforms, bigger bags, cutting the phone line, a getaway car. All
optional.

### 4. Go

- **Quiet:** keep the gun away and stay out of the staff's sight in staff areas.
  Turn off the security panel, hack the vault, bag the cash.
- **Loud:** aim at somebody or shoot. Hands go up, some guards fight. Drill the
  vault, or make the manager open it.
- You can also skip all of this: walk in and aim.

The HUD shows what you have bagged and what is still in the bank. A bag holds
$90,000, so you can't take everything alone.

### Police

Nobody comes until somebody calls:

- a teller at the alarm button or phone, when they are suspicious or nobody
  watches them,
- a customer who got out, or somebody outside who heard shots or the drill,
- the vault sensor, if the panel is still on,
- the alarm at night, if you don't reach the panel in time.

You see most calls start and have a few seconds: aim at them, or take the phone
away. After a call the police need 25 seconds. A silent alarm says nothing,
unless your crew has a lookout or a driver with the police radio. Who left
unseen gets no stars.

### Getting away

Lose the police, then bring the bags in. Who dies or is arrested is out, and
their bag stays on the ground for the others. The result shows what you took,
what you left, the time and a grade from S to D. The bank opens again after 15
minutes.

### What is different each time

The cash, how many guards, whether they walk around, whether they give up or
fight, a teller who tries anyway, a manager, a silent alarm, a time lock, and
sometimes a surprise on the day. A tip about a cash delivery means more money
and a nervous guard.

## Admin: marking places

Walk to a spot, face the way the person there should look, type `/heistadmin` (or
choose "Mark places" on the board) and press "Set here" next to it.

1. At a bank's front door: "Whole city", type a name, **New bank here**. On a
   controller, A on the name opens a keyboard.
2. **Vault** and at least one **Desk with staff**. With these the bank works.
3. Better with: **guard posts** (two or more let a guard walk), **security
   panel**, **back door**, **phone box outside**, **cameras**, **customers**,
   **getaway parking**. A choice on the board only works if its spot is marked.
4. **Whole city**: a few **prep job spots** (street corners, three or more),
   a **safehouse** and **drop-offs**. Without prep spots only the phone line can
   be prepared; without a safehouse or drop-off the crew just has to get away.
5. Stores need a front door, a till and a clerk: **New store here**.

At the front and back door the panel also remembers the nearest door, so it can
be locked. Stand within 3 m of it. If the wrong door locks, clear the spot.

"Open it for robbing now" ends the waiting time.

Staff and guards are made by each player's own game at the places the server
says, so everyone sees the same people doing the same things. A guard who
fights shoots at you in your game and at your friend in theirs.

## Settings

Everything is in `resources/heist/config.luau`: times, money, stars, how many
prep jobs, models. Edit, then `restart heist` in the server console. That ends
running jobs.
