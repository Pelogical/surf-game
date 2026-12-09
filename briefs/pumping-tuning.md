# Pumping and momentum tuning (gameplay-feel pass, 2026-12-09)

Numbers come from SurfCore `PumpTuningTests` on Linux CI (deterministic 60 Hz rules, Newport 4 ft right, shortboard,
Technique 5). They measure the rules, not how it feels on a phone: nobody has played this on a device yet.
All values live in `data/free.json` under `rhythm` and `momentum`; board differences in `data/board_classes.json`
(`ride.pumpCadenceQ10`).

## Shipped values and the variants tried

Steady thumb sweep of +/-16 (of 127) at 0.3 s per half stroke unless the row says otherwise. "on after" = seconds of
pumping before the game treats it as a pump (two full cycles is about 1.2 s at this cadence). "false on" = pump starts
out of 4 ordinary steering scripts. "paid" = board speed added by strokes in 6 s (mm/s). "kept 3 s later" = momentum
3 s after the thumb stops, as % of its peak. "carve mom range" = how far the reserve moves during 20 s of ordinary
carving with no pumping. "sloppy" = the same pump with 25% / 40% random timing jitter.

| variant | on after s | false on (of 4) | paid 6 s | v gain 6 s | mom 6 s % | kept 3 s later % | frantic paid | carve mom range % | sloppy 25% on | sloppy 40% on | sloppy 40% offs |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| shipped | 1.15 | 0 | 2116 | 4214 | 61 | 100 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| warmup 3 halves | 0.85 | 0 | 2146 | 4218 | 63 | 100 | 0 | 6.7 | 0.90 | 0.95 | 0 |
| warmup 5 halves | 1.45 | 0 | 2088 | 4199 | 60 | 101 | 0 | 6.7 | 1.42 | 1.40 | 0 |
| tolerance 30% | 1.15 | 0 | 2116 | 4214 | 61 | 100 | 0 | 6.7 | 1.17 | 5.27 | 0 |
| tolerance 60% | 1.15 | 0 | 2116 | 4214 | 61 | 100 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| minHalf 6 (faster ok) | 1.15 | 0 | 2116 | 4214 | 61 | 100 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| maxHalf 60 (slower ok) | 1.45 | 1 | 2040 | 4199 | 60 | 101 | 0 | 9.8 | 1.42 | 1.40 | 0 |
| stroke 340 mm/s | 1.15 | 0 | 1566 | 4108 | 57 | 102 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| stroke 620 mm/s | 1.15 | 0 | 2718 | 4321 | 66 | 99 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| release fast (200) | 1.15 | 0 | 2126 | 4222 | 62 | 100 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| mom gain x0.5 | 1.15 | 0 | 2123 | 4199 | 54 | 104 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| mom gain x2 | 1.15 | 0 | 2105 | 4237 | 75 | 97 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| mom decay x0.5 | 1.15 | 0 | 2116 | 4214 | 62 | 101 | 0 | 7.1 | 1.17 | 1.18 | 0 |
| mom decay x2 | 1.15 | 0 | 2116 | 4211 | 61 | 100 | 0 | 6.1 | 1.17 | 1.18 | 0 |
| mom loss x2 | 1.15 | 0 | 2116 | 4214 | 61 | 96 | 0 | 6.7 | 1.17 | 1.18 | 0 |
| mom band 300 | 1.15 | 0 | 2115 | 4217 | 64 | 99 | 0 | 9.8 | 1.17 | 1.18 | 0 |

Choices: warm-up stays at 4 half strokes (two full cycles, as briefed); 3 starts 0.3 s sooner with no false starts in these scripts but is under the two cycles asked for; 5 adds
0.3 s of dead time. Tolerance 440/1024 keeps a 40% sloppy rhythm recognised (30% would make it 5 s).
"maxHalf 60" gave one false start on steering, so slow sweeps stop at 0.83 s per half stroke.

## Cadence window (half stroke = one sweep one way)

| half stroke s | full cycle s | on after s | paid 6 s |
| 0.08 | 0.17 | - | 0 |
| 0.12 | 0.23 | - | 0 |
| 0.15 | 0.30 | 0.58 | 1877 |
| 0.20 | 0.40 | 0.77 | 2278 |
| 0.25 | 0.50 | 0.97 | 2273 |
| 0.30 | 0.60 | 1.15 | 2116 |
| 0.40 | 0.80 | 1.53 | 1765 |
| 0.50 | 1.00 | 1.92 | 1399 |
| 0.63 | 1.27 | 3.07 | 894 |
| 0.77 | 1.53 | 3.70 | 526 |
| 0.90 | 1.80 | - | 0 |
| 1.10 | 2.20 | - | 0 |
| amplitude of 127 | on after s | paid 6 s |

Faster than about 0.13 s per sweep is treated as spam (three in a row cost momentum); slower than about 0.85 s is
ordinary steering. The sweet spot is 0.2 to 0.3 s, which is a relaxed thumb rhythm.

## Sweep size (thumb travel, of 127)

| 6 | 2.13 | 1224 |
| 9 | 1.20 | 1670 |
| 12 | 1.17 | 1893 |
| 16 | 1.15 | 2116 |
| 24 | 1.13 | 2125 |
| 40 | 1.12 | 1647 |
| 70 | 1.10 | 1433 |
| 110 | - | 0 |


Small sweeps work (6 is recognised but pays little); 12 to 24 pays best; big sweeps pay less (over-steering scrubs);
past 140 a sweep is a turn and pumping hands over to it at once.

## Momentum reserve (data/free.json "momentum")

| knob | value | meaning |
| --- | --- | --- |
| startQ10 | 300 | reserve at drop-in, about 30% |
| gainByMomQ10 | 1024 to 0 above 64% | diminishing returns: the last 40% takes far longer to fill |
| decayPerS | 260 | slow bleed in ordinary surfing (none while pumping or in the tube) |
| retainTicks / pumpRetainTicks | 90 / 72 | no decay for 1.5 s after a landed move, 1.2 s after pumping stops |
| stallLoss / flatsLoss / foamLoss | 11000 / 7000 / 12000 | the substantial mistakes (of 65536): stalling, riding onto the flats, getting caught by the foam |
| franticLoss | 900 | per spam half stroke after the third in a row |
| tubeExitGain / tubeFallLoss | 3000 / 14000 | a clean barrel exit adds, a fall inside costs |
| chargeQ10 / keepQ10 / driveQ10 | 350 / 380 / 300 | how much of the reserve the bottom turn, top turns and the drive out of a turn draw on |

Boards (`pumpCadenceQ10`): fish 900 (quicker rhythm, pays most), shortboard 1024, midlength 1160, gun 1240,
longboard 1360 (slow long strokes; fast pumping on a longboard pays little).
