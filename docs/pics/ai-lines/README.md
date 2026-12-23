# The AI's lines in a whole Take and Hold match (Dec 22, Studio, PC 1920x1080)

The build was feature/feel (17586aa), with Take and Hold on. I played side 1 as regiment 1, with
foot 3 and 5 as my allies and horse 7. The enemy had foot 2, 4 and 6 and horse 8. Every 5 s I logged
the full state from the client: 216 samples over the match. The enemy won on points, 248 to 25.

| Picture | What it shows |
| --- | --- |
| 1-start | Deploy is over. My allies are already 60 studs ahead, one on each side of my place, and the enemy's three foot come on abreast. |
| 2-first-contact | About 1:40 in, at the town square. My two allies stand in line and fire, and the enemy's three face them. |
| 3-firefight-me-in-line | I walked up into the gap the allies had left me, between 3 and 5, and halted. Both lines stood and fired for about 80 s. |
| 4-brawl-at-square | My allies charged the enemy's weakened centre (2), and the fight turned into a brawl. |
| 5-lines-after-respawn | My allies came back from camp and stood on my flank, at the same depth as me (they dressed on me), with a firefight in line again. |
| 6-ghost-line-faint | The ghost line for my place (feature/feel-ghost). It is too faint to pick out among the smoke from this camera. |

Numbers from the log (share of samples while alive):

| Regiment | Charges | Square | Melee | Moving | Over 200 studs from any friend |
| --- | --- | --- | --- | --- | --- |
| 1 (me) | 0 | 0% | 2% | 7% | 10% |
| 3 ally | 4 | 11% | 11% | 30% | 9% |
| 5 ally | 2 | 5% | 10% | 29% | 10% |
| 7 horse | 4 | 0% | 11% | 54% | 10% |
| 2 enemy | 0 | 18% | 11% | 23% | 7% |
| 4 enemy | 2 | 21% | 10% | 20% | 1% |
| 6 enemy | 2 | 28% | 9% | 24% | 7% |
| 8 enemy horse | 4 | 0% | 9% | 41% | 32% |

The 5 s sampling can miss short charges, so the charge counts are a lower bound.

## Round 2 (feature/feel-2, 86a771e)

96 AI matches (holdtest, 3 foot and 1 horse a side, 250 points):

| | Value |
| --- | --- |
| Wins, south / north | 40 / 55, plus 1 draw |
| Average length | 19:47; 28 of 96 went to the clock |
| Charges a minute | about 0.7 |
| Musket share of deaths | 60% |
| Banners raised a match | 8.5 (5.5 before) |
| A regiment within 150 studs of its partner | 81% of the time |
| First shot | 1:08; stamina 85 at the first volley |

Studio, as the player, the first 2 minutes:

- My partner (3) waited at the start until I moved off. The other pair (5 and the horse 7) went together.
- My "Your place" line was put at the pair's objective at the town square, about 440 studs ahead, not beside my partner.
- The line exists (Neon, 0.1 transparent, with a Highlight), but I couldn't see it in Studio captures: at the eagle view it is about 2 px wide.
- 7-round2-pairs-marching: both sides' pairs marching on the square.
