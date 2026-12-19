# TURBO

Tunable Unfair Random Brutality Options: difficulty presets for Mud and Blood that stack on the game's own difficulty. The game makes each enemy first, with the Campaign's Normal, Hard, Unfair, Brutal or Masters, and TURBO changes him after that. On Unfair with TURBO on Urb, an enemy gets Unfair's extra health and CBT, then Urb doubles his health and triples his CBT, and a second soldier stands beside him.

Needs QuarterMaster 2.5.0 or newer.

## Presets

Pick one under Mod Operations > Mod Settings > TURBO > Difficulty. Vanilla changes nothing.

| | Furlough | Recruit | Green | Vanilla | Hardened | Grim | Urb |
|---|---|---|---|---|---|---|---|
| Enemy count | 50% | 75% | 90% | 100% | 125% | 150% | 200% |
| Enemy health | 60% | 75% | 90% | 100% | 125% | 150% | 200% |
| Enemy CBT at 10 and under | 50% | 70% | 90% | 100% | 200% | 300% | 300% |
| Enemy CBT at 60 and over | 70% | 80% | 90% | 100% | 120% | 150% | 300% |
| Enemy XP | 50% | 75% | 90% | 100% | 125% | 150% | 200% |
| Enemy pin resistance | +0 | +0 | +0 | +0 | +5 | +10 | +25 |
| Enemy vehicle count | 50% | 75% | 100% | 100% | 100% | 125% | 150% |
| Enemy vehicle health | 70% | 80% | 90% | 100% | 115% | 130% | 160% |
| Time between Classic waves | 150% | 125% | 110% | 100% | 90% | 80% | 65% |
| Damage your squad takes | 60% | 75% | 90% | 100% | 100% | 110% | 125% |
| XP your squad earns | 100% | 100% | 100% | 100% | 110% | 125% | 150% |
| TP you earn (Classic) | 100% | 100% | 100% | 100% | 105% | 110% | 120% |
| Extras | off | off | off | off | some | more | random |

CBT is multiplied more when it is low: a green rifleman on Grim gets three times his CBT, a veteran at 60 or more one and a half times, and the ones between something in between. CBT never goes above 100. Enemy vehicle crews follow the same curve.

Over 100%, the enemy count adds copies of each soldier beside him, with his unit, class and weapon: 150% is one copy half the time. Under 100%, some enemies are taken off the map as they arrive. Bodies and crews bailing out of a vehicle are never copied or taken away. Fixed enemy guns, such as the naval gun in its bunker or the R35 on its Tobruk, are never copied.

## Extras

Each extra is a chance in 100: enemies coming in from the top or bottom edge beside your line, riflemen carrying an SMG, an assault rifle or an MG, an extra enemy vehicle, and an enemy barrage on your line. Vehicles and barrages come with each Classic wave and every minute and a half of a Campaign battle. Hardened and Grim give some of them small chances. On Urb every chance is random, and each time one happens its chance is rolled again, so you can't learn the odds.

## Custom, saved presets and codes

Change any number and Difficulty switches to Custom, or to the preset the numbers match. The game's menu shows each preset's numbers. The launcher's Options tab can't work them out, so there they show only under Custom, and a saved preset shows as plain text you can't change.

Under Saved Presets and Codes:

- Type a name and Save. The preset joins the Difficulty list, and Delete removes the one Difficulty shows. Each is a file in `turbo_presets/` in the game's save folder, holding its code, so you can pass the files around too.
- Copy Share Code puts the numbers on the clipboard, for example `TURBO1 n150 h150 cl300 ch150 x150 p10 vn125 vh130 w80 d110 e125 t110 fl10 hv20 ar10 at10`. Paste Share Code loads one. A code with a wrong or missing number changes nothing.

## One difficulty per run

The difficulty is locked into a run, ironman style. A Campaign run starts with its first battle and lasts until it is won, lost or reset; a Classic run is one game. The enemies of a map built before that battle get the run's numbers when it starts. A change in the options starts with your next run, and This Run shows the one you're in. The run's difficulty shows top right in battle, and after each Campaign battle.

A Campaign that was already past its first step when you added TURBO plays on as Vanilla until it ends.

## The Urb medal

Win a whole Campaign on Urb and you get the Urb Medal, a ribbon whose metal follows the game's difficulty you won it on: iron on Normal, bronze on Hard, silver on Unfair, gold on Brutal and platinum on Masters. It stays on your profile. A save keeps it in a way the game without TURBO can still load.

## Works with other mods

TURBO changes enemies as they arrive, whoever sent them, so enemies from other mods' waves and factions get the same numbers.
