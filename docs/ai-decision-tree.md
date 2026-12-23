# Lines of Battle: AI decision tree

Dec 23, 2026

## How it works

AI regiments act in pairs, and each pair works out one number, its **Odds**, that sets how bold it is. A pair can be two AI regiments or one AI regiment with yours.

1. Every second, each pair goes down the lists below from the top and does the first line that fits. (The game already rechecks every regiment each second, with a 0.5 to 1.5 s reaction delay.)
2. The Odds come first. They decide whether the pair presses, fights, holds or backs up toward help.
3. Then the role list (infantry or cavalry) picks what each regiment of the pair does.

Numbers marked \* are my guesses to tune. Unmarked numbers are what the game uses today on feature/feel-2.

## Step 1: the Odds

Odds = our power ÷ their power, counting every regiment within 260 studs of the pair. 260 is the range the AI already uses to meet enemy foot.

Each regiment’s power is its men alive, times three things:

1. **Skill (outskilled).** Every regiment already has a tier from 1 to 5 in each stat. Take its average tier: tier 1 counts ×1.0, and each tier above adds 10%, so tier 5 counts ×1.4.\* The game’s own test has tier 5 beat tier 1 about 80% of the time, so 1.4 is about right.
2. **Who commands it.** A regiment a person commands counts ×1.2\*, because people play smarter than our AI. If that person is on a streak (killed more than twice what they lost in the last 2 minutes\*), it counts ×1.4\* instead.
3. **Its state.** Out of wind (stamina under 25) ×0.6. In column or on the march ×0.7. In square ×0.5 against foot. Horse counts ×1.5 its men while the enemy foot is not in square.\*

The Odds then fall in one of four bands:

- **Ahead:** 1.5 or more
- **Even:** 0.75 to 1.5
- **Behind:** 0.5 to 0.75
- **Swamped:** under 0.5

Example: two tier 1 foot regiments of 40 (power 80) meet a tier 3 regiment of 40 led by a person (40 × 1.2 × 1.2 = 58). Odds = 80 ÷ 58 = 1.4, so Even, even though they have twice the men.

## Step 2: every pair, top first

1. *Partner more than 80 studs away?*\* Close up. In a fight the one behind moves up; on a march the one ahead waits.
2. **Swamped?** Fighting retreat toward the nearest friendly pair: step back about 40 studs\*, face about, fire, repeat. Never turn their backs. Only when a friendly pair is within 300 studs\*, at most 100 studs\* in all, and once a minute.\* They step back facing the enemy, at under half speed, so a chaser catches them. With no friends that near, they stand and fight like Behind. Stop once the Odds are back to Even or they reach friends.
3. **Behind?** Hold ground: stand and fire, no charges, and call for help. The nearest free pair within 400 studs\* answers.
4. *A friendly pair Behind or Swamped within 400 studs, and we are Even or better?*\* Go help. Skip this if we hold a node with an enemy within 200 studs of it.
5. **Enemy within 260 studs?** Drop any march, face them and fight by the role lists below.
6. **No enemy near, Take and Hold, losing on points?** The pair nearest a free node goes and takes it.
7. **No enemy near, otherwise?** Walk toward the nearest enemy pair, taking any node on the way. If two are about the same distance (within 100 studs\*), pick the one with the best Odds for us.

Line 5 is above the points lines on purpose: a pair marching to a node stops and reacts when an enemy comes within 260 studs, instead of ignoring enemies on the way.

**Steadiness** (Dec 23): a pair stays on its line at least 6 s unless danger calls (Behind or Swamped, or an enemy comes near on the march), a band changes only once the Odds are 10% past its edge for 4 s (30% past: at once), and a regiment that set off keeps on to its place 7 s unless something real happens; places within 18 studs and 20 degrees count as the same. Line 6 also applies when level on points, not only behind. Numbers in `Balance.ai.steady`; see docs/take-and-hold.md.

## Infantry, when fighting

1. **Horse about to hit us?** (Charging us, or within 140 studs and round on our flank.) Form square. Leave it 6 s after the horse is beyond 150 studs.
2. **Enemy in square within musket range?** Fire at it. A square is packed and can barely fire back, and our horse keeps it in square.
3. **Charge?** Only with stamina 25 or more and 30 s since the last charge. What it may charge depends on the Odds:
   1. Ahead: guns, a flank or rear within 50 studs, or a regiment with half our men or fewer.\*
   2. Even: guns, a flank or rear within 50 studs, or a regiment with 40% of our men or fewer (today’s rule).
   3. Behind or Swamped: only guns within 50 studs.\*
   4. Never a square, never horse.
4. **When one charges,** the partner keeps firing at the same target until our men are 30 studs from it, then switches to the next enemy.
5. **In musket range?** Halt in line and fire. How close it stands depends on the Odds:
   1. Ahead: 80 studs\* (about 18% of balls hit here).
   2. Even: 120 studs (today: 0.8 of the 150-stud effective range; about 14% hit).
   3. Behind: 150 studs\*, at the edge of effective range, waiting for help.
6. **Who to shoot:** whoever is shooting at us first (today’s rule), then the partner’s target, so the pair’s fire lands on one regiment.\* Otherwise the nearest, weakest one.
7. **Otherwise,** walk up beside the partner.

## Cavalry, when fighting

1. **In hand to hand for 6 to 10 s?** Ride out 130 studs toward the partner and rest. Stay to finish an enemy under 35% of our men, or when we are down to 8 men.
2. **Stamina under 65?** Rest behind the partner until it is back to 95.
3. **Enemy horse charging or flanking our partner?** Counter-charge it if we have 60% of its men or more. If not, the partner forms square instead.
4. **Opening to charge?** What counts depends on the Odds:
   1. Always: guns, foot already in hand to hand with our partner (the best moment), or foot in column or on the march within 90 studs.
   2. Ahead: also a flank or rear of foot worn to 70%, foot down to half our men head-on, and the flank of a fresh line our partner’s fire is holding in place within 120 studs.\*
   3. Even: a flank or rear of foot worn to 60%\*, foot down to half our men head-on, and (Jeremy, Dec 22 10:17 PM: "Also when even") the flank of a fresh line our partner’s fire is holding in place within 120 studs.\*
   4. Behind or Swamped: only the “always” ones.
5. **Never** charge a square or a fresh line facing us. If the prey forms square in time, leave it alone for 40 s.
6. **Foot that can square in time is no target** (Jeremy Dec 23). Whatever the band, horse rides at foot only if it is engaged with ours (hand to hand, a firefight, pinned), in column or on the march, shaken or disordered, or too near to square before the horse is on it (its square time, 6 s from line ×Discipline, against the horse's time to reach it: at the run to charge range 120, then at the charge). Foot already forming square never is. Guns and enemy horse as before.
7. **After a ride out** (a charge over, a fight left, a ride given up) it rests at its waiting place by its partner for 25 s\*: only enemy horse after its partner, or an opening (by line 6) within 120 studs\*, takes it out before that.
8. **Otherwise,** wait 60 studs off the partner’s open flank and at least 190 studs from enemy foot.

Today the horse charges flanks once foot is worn to 70%. The 60% in Even comes from your idea of waiting until a regiment is down to 50 to 60%; when Ahead it goes a little sooner.

## Pair combos

These fall out of the lists above, so a pair looks like it has a plan:

- **Fire and charge (two foot):** both fire on one regiment; when it drops to 40% (or half, when Ahead), one charges while the other keeps firing.
- **Fire and ride (foot and horse):** the foot fires a regiment down to 60%; the horse goes round its flank.
- **Pin and hit:** the foot holds a fresh enemy line in a firefight; when Ahead, the horse hits its flank.
- **Square trap:** enemy foot forms square against our horse; our foot shoots the packed square while the horse stays in sight to keep them in it.
- **Guard:** enemy horse goes for our foot; our foot forms square and our horse counter-charges it.

## With you as the partner

- You lead. The AI regiment stands on your open side, 15 studs from you, facing the same way.
- It uses your Odds and fires at what you fire at.
- It charges when you charge, if its own Odds allow, and falls back when you fall back.
- If your officer dies, your regiment goes back to you (today’s rule) and the AI partner goes with it.
- Against an enemy regiment a person commands, the AI counts that regiment as stronger (×1.2, or ×1.4 on a streak), so it gives good players more respect.

## What the game has today, and what is new

Already in the game (feature/feel-2), so the tree can use it as is:

- Men alive and starting men per regiment
- The five stat tiers (1 to 5) per regiment
- Which regiments a person commands
- Stamina, formation (line, column, square), marching or not
- Front, flank or rear of a regiment from any spot
- Charge cooldown (30 s), musket ranges (150 effective, 200 max), square rules
- Brigades and nodes in Take and Hold

New to build:

- The Odds number and its four bands
- A running tally of kills and losses per regiment for the last 2 minutes (the game counts kills per volley but keeps no tally), for the streak
- Pairs in place of brigades of three (already being built tonight)
- The fighting retreat, help calls and shared targets

There is no player rating in the game yet, so “outskilled” means the regiment’s tiers plus whether a person commands it and how they are doing this match.

## Choices for Jeremy

1. **Fighting retreat when Swamped.** Your rule is that troops stay till they’re gone. A Swamped pair backing up toward help while still firing keeps that rule, since it never leaves the fight. Keep it, or have Swamped pairs stand and fight like Behind?
2. **How much a person counts.** ×1.2, and ×1.4 on a streak. Higher makes the AI more careful against players.
3. **Cavalry on a fresh flank.** ANSWERED Dec 22 10:17 PM: also when Even. And a person counting ×1.2 / ×1.4 is "okay for now".
