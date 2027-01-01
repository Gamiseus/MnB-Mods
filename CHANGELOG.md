# Mods changelog

One changelog for every mod in this folder, grouped by mod. Each mod has its own version, `Major.Minor.Patch`, with the same meaning as QuarterMaster's:

- **Major**: the mod is redone from the ground up.
- **Minor**: large update; things behave noticeably differently.
- **Patch**: fixes and small changes that keep behaviour.

## TURBO

### 1.1.0

- Hardened, Grim and Urb are much easier. Their numbers multiply each other, and Urb's enemy came out about twenty times as strong as Vanilla's: a scripted player won none of 48 Campaign missions on Urb, and none on Grim
- they are now even steps apart, and a Campaign on Urb, on the game's Normal, can be won by the very best players
- Urb's random chances run from 3 to 30 in 100 instead of 5 to 60
- extra vehicles and barrages come every three minutes of a Campaign battle instead of every minute and a half, and the vehicles are light ones until step 15 of a Campaign or wave 20 of Classic
- a run already started on one of these presets gets the new numbers, and still earns the Urb Medal
- share codes made from the old presets still work, as Custom
- the Urb Medal helps in later Campaigns, more with each metal, and only the best one counts. Replacements arrive with 5 to 30 XP, and every three minutes of a battle there is a 5 to 20% chance of help: supplies, men, a tank or a barrage
- your best medal shows top right in Campaign battles, and the men alive at the win get a Campaign Star

### 1.0.0

- difficulty presets that stack on the game's own: Furlough, Recruit, Green, Vanilla, Hardened, Grim and Urb, and Custom
- enemy count (copies beside each soldier, or fewer), health, CBT (multiplied more when it is low, never above 100), XP and pin resistance; enemy vehicle count and health
- time between Classic's waves; damage your squad takes, the XP it earns and Classic's TP
- extras with a chance each: enemies from the flanks, heavier weapons, an extra vehicle, enemy artillery; on Urb the chances are random and rolled again each time
- saved presets by name, and share codes to copy and paste
- the difficulty is locked into a run, a Campaign or a Classic game, and shown in battle and after Campaign battles
- the Urb Medal for winning the Campaign on Urb, in iron, bronze, silver, gold or platinum by the game's difficulty

## PerfKit

### 1.6.3

- fixed for Mud and Blood 1.0b: the search for the Allied front line is fast again. 1.0b can also ask for the able men only, and PerfKit answers that too

### 1.6.2

- fixed: once a Stuart, Sherman, Greyhound or M20 had been destroyed, the game could no longer save, and Mazocore crashed as its map moved back ("attempt to perform arithmetic on field '_pkExpire'"). The game lists one piece of their debris twice, and PerfKit baked it twice
- leaves the game's check of who an explosion hurts as it is, so mods that change that check work beside PerfKit. It is as fast as before

### 1.6.1

- a decal that can't be drawn no longer stops the game with "present cannot be called while a Canvas is active". In co-op a teammate's game goes on after such an error, and with PerfKit it crashed

### 1.6.0

- decals and particles that mods add through QuarterMaster (`QM.Decals`, `QM.Particles`) are baked and skipped off screen like the game's own
- maps taller than the game's: blood, craters and settled debris are baked in rows as well as columns. Before, whatever lay below the first screen was not drawn there
- what is on screen is read from how the map is drawn, so a mod that zooms or scrolls down shows it all
- shorter hitches at the decal limit: redrawing one part of the baked layer looks only at the decals near it
- sight checks look only at what lies along the line instead of everything on the map, with the same answers (new option **Faster Sight Checks**, on by default). In a test battle with 584 soldiers on a map five times the usual height, updating a frame went from 11.7 ms to 3.9, and the slowest frame from 87 ms to 25
- works beside another mod that takes the same drawing layer: PerfKit bakes first and passes on what it draws live
- needs QuarterMaster 3.1.0

### 1.5.0

- for Mud and Blood 1.0: the decal and particle loops are matched in their 1.0 form, and draw what 1.0 draws there: a cannon's casing with its outline and shadow, a Pionier's body, the landing's sea foam faint, muzzle and gun flashes hidden at night
- the particle removal patches are gone: 1.0 takes expired particles out in one pass itself
- baked debris goes into 1.0's saves with the lifespan it has left, and stays baked
- a particle the game counts as part of play (one with a callback or a target) is never baked
- Mazocore: baked debris goes back on the game's list before the long map shifts, so it moves with everything else; the decal layer is drawn again
- the broom clears baked debris only in Classic, where 1.0's broom still sweeps
- draws through QuarterMaster's layers (needs QuarterMaster 3.0.0): the game's decal, particle and top particle loops are no longer replaced. PerfKit runs the game's own loops over what is on screen, and bakes decals and settled debris by running them onto its canvases, so what another mod changed in those loops is drawn and baked too. Its own copies of the game's drawing (casings, flashes, sea foam) are gone
- the particle registry is QuarterMaster's (`QM.Particles`): a registered type lives on QuarterMaster's list. `PerfKit.Particles.register`, `spawn`, `isRegistered` and `keepLive` call it
- decals and particles marked live in QuarterMaster (`QM.Decals.live`, `QM.Particles.live`) are never baked, and `QM.Decals.changed()` redraws the decal layer

### 1.4.3

- finished explosions are taken off the game's list wherever they are; the game removes them only within 1,000 px of the camera, so on a long map the far ones stayed on the list all battle
- README: `PerfKit.Particles.kill` documented for mods that would otherwise patch the same particle lines

### 1.4.2

- fixed map objects and decals that QuarterMaster gives an image of their own (a mod's placed objects, map variants) drawn with the game's image while decal baking was on or off: PerfKit's decal loop now asks QuarterMaster for the picture, as the game's own loop does with QuarterMaster

### 1.4.1

- patches are listed under groups on the launcher's Patches tab
- sprite atlas: images QuarterMaster shows at another size than their pixels are no longer drawn at half size; ones it moves, turns or mirrors in their box stay out of the atlas

### 1.4.0

- `alliedFrontLine` reads the front from the per-frame sorting instead of walking every soldier; with no flagged Allied soldier the game's own function answers
- `numberOfOGs`, asked before every shot, counts the award holders once per frame and again when an award is given
- `closestflaggedEnemy` tries the nearest enemy first: same answer, a fraction of the sight checks
- a machine gunner's target search no longer builds a debug text for every enemy out of range
- settled debris: chunks that come due together are redrawn one per frame instead of all in one
- profile report: the six most common particle types, the settled debris count, and the graphics card, processor threads and window size
- `PerfKit.Near.alliedFront`, `closestFlagged`, `originals`, `awardGiven`; `PerfKit.Particles.MAX_REDRAWS`

### 1.3.1

- release zip holds a single `PerfKit/` folder again (v2.0's zips had the files loose)
- marked as conflicting with GCore: installed together, the two break each other
- the per-frame sorting also answers `axisNearby`, `alliedNearby`, `alliedAround`, `alliedCloseBy`, `friendlyNearby`, `friendlyNearby2`, `soldierNearby` and `checkObstruction`
- `convertedId` looks a soldier's place up instead of walking the list; the place is checked before use
- `propagandaGathering` does nothing when no pamphlet is on the map
- `PerfKit.Near.countOf`, `countOwn`, `countAll`, `indexOf`, `decalNamed`

### 1.3.0

- faster enemy-nearby checks (option, on by default): `enemyNearby`, `friendliesCloseToTarget` and `enemyCqc` count from a per-frame sorting of the soldiers by faction and map column instead of walking every soldier
- a soldier who changes sides is counted on his new side one frame later; everything else as the game counts
- explosions: the explosion's building is worked out once, not once per soldier; in the open no soldier's building is looked up
- explosions: the cover-save sound is copied only when it plays, not for every soldier on the map
- `PerfKit.Near.count(soldier, radius, each)`, `PerfKit.buildingOf`, `PerfKit.laterSound`

### 1.2.1

- profiler no longer halves the frame rate: calls are only counted during calibration, and the most-called functions are put back after two frames and left alone
- building checks (`getOccupantBuildingId`, `insideBuilding`) and `slowedDown` look at the kind of ground area before working out a distance
- explosion damage asks once per soldier whether soldier and explosion share a building, not up to three times

### 1.2.0

- larger JIT code cache (option, on by default): 20000 traces and 32 MB instead of LuaJIT's 1000 and 512 KB, so big battles stop throwing compiled code away
- expired particles are removed in one pass after the game's update instead of one `table.remove` each; a particle behind an expired one no longer skips a frame
- overlay (F11): JIT line with traces compiled, given up, and times everything was thrown away
- profiler: the particle update's parts are listed separately (`PerfKit.Particles.gameUpdate`, `settle`, `expire`); report label says which JIT cache was in use
- `PerfKit.Particles.kill(list, i, particle)`, `runSwept(list, fn, dt)`

### 1.1.1

- fixed the once-a-second hitch with many fires and decals: the game's fire update looks each decal name up instead of pattern-searching it per fire
- `slowedDown` asks for the tactical buff once per call instead of once per ground area; same result
- profiler: calibration lasts at least 1.25 s, so once-a-second work is seen
- profiler: report names the slowest frame and the functions it went to

### 1.1.0

- profiler rewritten: times every named function on the game's own thread; no second thread, so it cannot freeze the game
- report: own and total time per frame, calls per frame, functions called too often to time, JIT compile and flush counts, measuring cost
- LuaJIT's line sampler kept as an option, off by default (froze the game again while left idle); report says to restart afterwards
- `PerfKit.Profiler.start(seconds, label, how)`

### 1.0.1

- fixed game freezing when a profile finished: the report is saved first and the sampler is left on, idle, instead of being stopped
- profiler: second and later profiles reuse the running sampler

### 1.0.0

- new mod, from GCore's performance parts; replaces no game files
- decal baking: tracked by identity, redraws only the chunk that changed
- settled debris baked until it expires or the broom is used
- off-screen particles skipped; colour set only when it changes
- particle registry: `PerfKit.Particles.register`, `spawn`, `keepLive`
- profiler (Ctrl+F11): 10 seconds, report in `Mods/qm/perfkit-profile.txt`
- texture atlas (option, off by default)
- overlay (F11): FPS, draw calls, baked counts, atlas
- log growth warning in debug mode
- dropped from GCore: whole-file particle system, forced VSync off, benchmark keys

## SaveGuard

For Mud and Blood before 1.0. Since 1.0 the game splits large saves so they load, and leaves passing effects out of them itself.

### 1.0.2

- only works on the game before 1.0. On 1.0 and later it leaves saves to the game: 1.0 checks the particle lists when it reads a save, and SaveGuard's empty ones failed that check, so a battle never started
- hooks into the game's `includes/ser.lua` instead of replacing the file

### 1.0.1

- release zip holds a single `SaveGuard/` folder again (v2.0's zips had the files loose)
- marked as conflicting with GCore: installed together, the two break each other

### 1.0.0

- new mod, from GCore's serializer, unchanged

## Wayfinder

### 1.5.0

- soldiers follow their paths with the game's own steering: at each waypoint it takes them round fires, wire, solid objects and the mines their side knows of. Wayfinder's own changes to how the game moves infantry are gone, so it no longer clashes with mods that change the same code
- soldiers look further ahead for what to go round: half the way they have left, from 260 px (the game's) to 1200
- solid objects follow their pictures instead of one box round all of it. The beach hedgehog is solid only in its middle, so its cover can be used; the gaps in a row of dragon's teeth always let a soldier through; loose bricks and a radar's crates no longer block a wide area
- with Building Walls And Cover on, soldiers go in and out by the doors instead of through the walls, and round the furniture
- a soldier held back gets a new path after half a second and is let through after two, but never into a fire
- fixed: a soldier sent to the spot he was last sent to, from somewhere else, could start off without a path
- fixed: in Mazocore, soldiers' paths and the grid go with the world when the game moves it back, and the grid covers all the ground built so far
- fixed: objects beyond 9000 px on long maps were not on the grid
- a soldier stops within 10 px of his order, as in the game (before, within 2)
- needs QuarterMaster 3.1.0
- for other mods: `pathfinding.solidBoxes(placeable)` gives an object's solid boxes on the map; `SOLID_PLACEABLES` lists several boxes a name; `hazardSteer` and `resolveObstacleCollision` are gone

### 1.4.0

- for Mud and Blood 1.0: the infantry walk, the arrival distance and the vehicle turn are matched in their 1.0 form
- 1.0 steers soldiers round fire and wire on the straight line to their order. A soldier on a Wayfinder path or a Direct Move order keeps to it; one standing in a fire still takes the game's step out of it. With Pathfinding For Your Soldiers off, the game steers your soldiers as it does
- vehicles: the turn moved into 1.0's own traffic code, which takes vehicles round buildings and each other. A vehicle heads for its next waypoint unless the traffic is taking it round a corner

### 1.3.2

- Building Walls And Cover is now off by default: sight and cover in and around buildings are the game's unless you turn it on in Mod Settings
- structure profiles: took out the cover strips no shooter could ever fire at across their object: beside hearths, stoves, dressers and tombs (they block sight, so they already hide a soldier), beside furniture against a blind wall (the barn's trough and hay bales, the workshop's tyres, the mausoleum's urns, crates in corners of the pillbox, the casemate and the German house, the map tables of the manor and the casemate, the tent's sandbags and generator), and along blind walls when fortified (the box car's ends, the small house's gables, three blind stretches of the church apse). The barrels and sacks in the German house no longer block the way
- structure profiles: moved shapes onto the art for the barn's trough and the crate thrown out of its wreck, the workshop's tyres, the manor's hall hearth, windows and front door, the cover beside the beds, the crates in the medium German house, the logs of the tiny house's wreck and the inner cover of the partly standing ruin. In a wreck, cover that ran through a hearth or stove still standing there now stops at it

### 1.3.1

- structure profiles: cover is now the ground beside what gives it, where a soldier stands: inside each window, along each side of pews, furniture and sandbags, and on both sides of broken walls and ruins. Before, it lay on the objects themselves, so a soldier had to stand on a pew or in a wall to get it. Pews, crates, beds, tables and sandbags are marked as obstacles, and hearths, stoves, dressers and tombs now block sight
- Building Walls And Cover (Mod Settings, on by default): off, the walls, windows, doors and cover of structures.toml are taken away and sight and cover in and around buildings are the game's
- fixed a failing path solver going unnoticed: soldiers quietly walked straight at their destination; the error is now in the game log and on the launcher's Health card, with its line in pathfinding.lua

### 1.3.0

- fixed the enemy flowing round buildings instead of using their cover: paths treated every building but the one a soldier started in or was sent to as a wall (since 1.2.0, as four times the cost of open ground), where the game walks soldiers straight through buildings; a building's floor on the way now counts as cover, so soldiers pass through it and fight from it
- Path Through Buildings now means walking through buildings as the game does; off, paths go round them as before
- patches are listed under groups on the launcher's Patches tab
- the navigation grid overlay's keybind id is `wayfinder_navgrid_overlay`; a key you had rebound for it goes back to Shift+F9

### 1.2.0

- fixed soldiers getting stuck on dragon's teeth and other objects: the push-back that keeps them out of solid objects could pin a soldier in place for good; now a soldier held back gets a new path from where he stands, and one still held back after 2 s steps across, as the game itself allows
- fixed soldiers standing still at the end of a path that cannot reach their destination (objects closing it off); they now cross the rest
- grid cells are 16 px instead of 32, and an object marks every cell it touches, so thin walls and fences leave no gaps
- solid objects use the game's own placeable names and the size of their sprites, scaled and turned as the game draws them; added barrel and breastwork walls, cart barricades, cars, carts, trucks, tractors, wagons, cannons, radar bases, stacks and piles, hay, crates, barrels, wheelbarrows and tombs
- a soldier's width is kept clear round solid objects, and the collision only stops a step into the object itself, so paths no longer brush and snag on them
- soldiers on a path aim at their next waypoint every frame and turn close to it, instead of drifting into what the path goes round
- rocks are walkable for soldiers, as in the game; vehicles still go round
- added option: Infantry Collision (on by default); off, soldiers can cross any object, as in the game, while paths still prefer to go round
- added options: Fine Tuned Collisions, a submenu with one switch per kind of object (Dragon's Teeth, Hedgehogs And Obstacles, Barricades, Low Walls, Fences, Palisades, Vehicles And Wagons, Cannons, Radar Bases, Stacks And Piles, Hay, Crates And Barrels, Tombs); Low Walls and Fences are off by default, since maps lay them in lines as cover to climb over; vehicles go round every kind
- added option: Path Through Buildings (on by default); paths may lead through a building when going round is far longer; before, soldiers could only enter the building they started in or were sent to
- needs QuarterMaster 2.0.2 or newer, for the Fine Tuned Collisions submenu
- removed grid rules for things the game does not have (a roads table, impassable and no-go fields, mines among placeables, sight blockers other than smoke)
- the grid is rebuilt only when something it is built from changed, instead of every second
- `pathfinding.SOLID_PLACEABLES`, `COLLISION_KINDS`, `collides(name)`, `BODY_RADIUS`, `MARGIN_COST`, `VAULT_COST`, `BUILDING_COST`, `CORRIDOR_MAX_COST`, `MAX_EXPANSIONS`, `NEAREST_SEARCH`, `UNSTICK_REPLAN`, `UNSTICK_PASS`

### 1.1.0

- added option: Pathfinding For Your Soldiers (on by default); off, the player's soldiers walk straight to where they are sent, as in the game, with no detour and no shifted destination; the enemy and allied AI still use pathfinding
- added keybind: Direct Move (hold X while giving a move order); that order is walked straight, through wire, fire or anything else, and the next order without the key uses pathfinding again
- fires are avoided as far out as they burn: a fire's size times 75 px (up to 150 px) plus a margin; before, large fires were skirted inside their burn radius, and orders into them were moved too short a way out
- `pathfinding.movesDirect(unit)`, `captureOrder()`, `afterOrder(order)`, `fireRadius(fire)`

### 1.0.2

- fixed soldiers spotting mines from far away: every mine in range was marked at once, skipping the game's pause between finds; mines are now spotted one at a time again, at the game's range

### 1.0.1

- release zip holds a single `Wayfinder/` folder again (v2.0's zips had the files loose)
- marked as conflicting with GCore: installed together, the two break each other
- path requests no longer copy a cost grid to the worker each time; the grid is sent once per rebuild and the worker works out each unit's costs

### 1.0.0

- new mod, from GCore's pathfinding
- normal movement uses the background solver (option)
- safe-destination check once per order, and its option now works
- worker thread stops on quit
- answers for an old destination are dropped

## TrueSight

### 1.1.0

- buildings whose walls a mod has drawn (Wayfinder's Building Walls And Cover): the overlay's rays and `los_physics.castRay` stop at the walls and pass windows and doors, and the building is no longer one solid block to them

### 1.0.2

- patches are listed under groups on the launcher's Patches tab
- the line of sight overlay's keybind id is `true_sight_los_overlay`; a key you had rebound for it goes back to F10

### 1.0.1

- release zip holds a single `TrueSight/` folder again (v2.0's zips had the files loose)
- marked as conflicting with GCore: installed together, the two break each other

### 1.0.0

- new mod, from GCore's line of sight
- obstacle world rebuilt on change or every 10 frames, not every frame

## SquadTactics

### 2.2.1

- React To Contact no longer traps a soldier in a loop of stopping, getting pinned and stopping again: the few seconds he walks on between two stops count only while he really walks, not while he is pinned, crouched under fire or held by the game, and after being pinned or panicking he walks on for those seconds before stopping again

### 2.2.0

- Move Without Stopping: hold Ctrl while giving a move order and the soldiers keep moving when they see the enemy instead of stopping to fire; a later order without it lets them react again. Rebind it under the Squad Tactics tab in the controls
- Shift and Ctrl together give the game's plain order with no stops

### 2.1.1

- patches are listed under groups on the launcher's Patches tab
- React To Contact gives its fire orders through QuarterMaster's AI hook (`QM.AI.target`) instead of setting the game's targeting fields itself; needs QuarterMaster 2.4.0
- fixed a crash (`ai.lua`: attempt to compare number with nil) when a machine gunner who had stopped to fire was halted: his target list was empty, so the game's switch between targets at each shot left him aiming at nothing
- a machine gunner who stops to fire keeps firing at the enemy he stopped for instead of switching to old targets

### 2.1.0

- React To Contact rewritten: a soldier on a move order who sees the enemy stops, aims, fires a couple of rounds and carries on; while the enemy stays in sight he stops again every few seconds
- the stop uses the game's own pause, so the order, its destination and the Wayfinder path are kept; nothing to resume
- no more running for cover, veterans firing first, or waiting for the area to be clear
- the soldier fires at the enemy he stopped for: semi-automatics and automatics get a burst to fire, and vehicles are aimed at as vehicles (before, the game dropped those targets and picked its own)
- a soldier with an empty or jammed gun keeps moving; one pinned, retreating or panicking is left to the game
- `SquadTactics.Reaction.BURST`, `MAX_STOP`, `COOLDOWN`; `NEAR_RANGE` and `COVER_RADIUS` removed

### 2.0.1

- release zip holds a single `SquadTactics/` folder again (v2.0's zips had the files loose)
- marked as conflicting with TacticalOverhaul: installed together, the two break each other
- fixed the game locking up with more than 100 soldiers under the player's command: the Germans' answer to an oversized squad looped while a 1-100 roll was under the squad's size; the chance is capped at 90
- groups of more than 24 soldiers are placed in a plain block; placing 420 spot by spot took about a second
- log line before placing a group of 50 or more

### 2.0.0

- rewritten; was TacticalOverhaul
- contact reactions moved from a 550-line patch into `combat_reaction.lua`
- threat scan about 5 times a second per moving soldier, sight checks to the 4 nearest enemies only; none while standing still
- reaction state kept beside the soldier, not saved
- move orders: two one-line hooks around the game's own code, no copied game code
- fixed crash with Squad Size Limit set to OFF
- added option: React To Contact
- needs Wayfinder; uses TrueSight when present

## SeasonalEvents

### 2.0.4

- for Mud and Blood 1.0b: Germans and zombies fight each other again on Halloween, and the zombie speed option works again. For 1.0 and 1.0a, stay on 2.0.3

### 2.0.3

- for Mud and Blood 1.0: a vehicle's choice of infantry target asks the event who is hostile again (1.0 added a second line to that check)

### 2.0.2

- patches are listed under groups on the launcher's Patches tab
- deaths come from QuarterMaster's `soldier_killed` event instead of three patches on the game's death and hand-to-hand code; Halloween's "Zombie Kills Only" reads the killer from it; needs QuarterMaster 2.4.0
- event modules: `onDeath(dude, core, killer, weapon)`; `onCqcHit` is gone

### 2.0.1

- release zip holds a single `SeasonalEvents/` folder again (v2.0's zips had the files loose)
- marked as conflicting with GSpecialEvents: installed together, the two break each other

### 2.0.0

- rewritten; was GSpecialEvents
- settings come from Mod Settings only; `saveSpecialEvents.lua` no longer used
- changing the event in Mod Settings applies while playing
- `SpecialEvents.register(name, module)` for other mods
- hostility check no longer wrapped in `pcall` on every call
- fixed zombie speed option being applied twice
- fixed "Auto" falling back to Halloween without a calendar
- removed empty Xmas, Remembrance and general modules (those events run as the game has them)
- no longer needs GCore

## Removed

- GCore: split into PerfKit, SaveGuard, Wayfinder and TrueSight
- GConsole, GDumper: replaced by QuarterMaster's debug mode and developer commands
