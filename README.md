# Mods for Mud and Blood

Mods I make for Mud and Blood. All of them need the [QuarterMaster](https://github.com/Gamiseus/QuarterMaster) mod loader. Changes are in [CHANGELOG.md](CHANGELOG.md).

| Mod | Changes gameplay? | What it does |
|---|---|---|
| [PerfKit](PerfKit/) | No | Bakes decals and settled debris onto canvases, skips off-screen particles, optional texture atlas. Has a profiler that says where the frame time goes, and a registry for mods that add particle types. Replaces no game files. |
| [SaveGuard](SaveGuard/) | No (saves only) | Only for the game before 1.0; since then the game does this itself. Leaves particles, floating text and combat litter out of save files. Fixes the `main function has more than 65536 constants` crash on load. |
| [Wayfinder](Wayfinder/) | Yes | A* pathfinding for infantry and vehicles, solved on a background thread. Units route around obstacles and hazards. |
| [TrueSight](TrueSight/) | Yes | Line of sight by ray casting against real obstacle shapes (Box2D) in place of the game's sampled check. |
| [SquadTactics](SquadTactics/) | Yes | Group move orders that place soldiers by role, soldiers that react to contact, and a configurable squad size limit. Needs Wayfinder; uses TrueSight when present. |
| [SeasonalEvents](SeasonalEvents/) | Yes | Pick the active special event. Events are modules; Halloween becomes a three-way fight. |
| [TURBO](TURBO/) | Yes | Difficulty presets that stack on the game's own, from Furlough to Urb, with Custom, saved presets and share codes. Each is locked into a run; winning the Campaign on Urb earns the Urb Medal. |

## Download

Each mod is a zip on the [latest release](https://github.com/Gamiseus/MnB-Mods/releases/latest): `PerfKit.zip`, `SaveGuard.zip`, `Wayfinder.zip`, `TrueSight.zip`, `SquadTactics.zip`, `SeasonalEvents.zip`, `TURBO.zip`. Import it in the QuarterMaster launcher.

Without the launcher, install QuarterMaster, then extract the zip into the `Mods` folder in the game folder. Each zip holds one folder named after the mod, so you get `Mods/PerfKit/` and so on.

## Coming from the old mods

The mods no longer carry the "G" prefix. GCore, the all-in-one core mod, is now PerfKit, SaveGuard, Wayfinder and TrueSight, so you can take the performance work without the gameplay changes. GConsole and GDumper have no replacement mod: QuarterMaster's debug mode and developer commands do their jobs.

Remove GCore, GSpecialEvents and TacticalOverhaul first. They clash with the mods that replace them, and the launcher reports the pair as a conflict.
