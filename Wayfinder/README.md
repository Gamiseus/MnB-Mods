# Wayfinder

A* pathfinding for infantry and vehicles on a 16 px grid. Units route around solid objects, trees, wire, fire and known mines, and walk through buildings as the game has them do. Paths are solved on a background thread. Soldiers walk them with the game's own steering: Wayfinder gives it the next waypoint, and the solid objects and known mines to go round. This changes how units move. Needs QuarterMaster 3.1.0.

The grid is built from the game's own objects:

- Solid objects whose collision is on (see the collision options below), by the solid parts of their pictures, scaled and turned as the game draws them: dragon's teeth, hedgehogs, barricades, barrel and breastwork walls, fences, palisades, cars, carts, trucks, tractors, wagons, cannons, radar bases, stacks and piles, hay, crates, barrels, wheelbarrows and tombs. A soldier's width round each is kept clear, so paths do not brush them, and a gap a soldier fits through stays open.
- Buildings are walked through, as in the game: a building's floor on the way counts as cover, so soldiers pass through it and use it.
- Rocks are walkable, as in the game (soldiers can stand on them); vehicles go round.
- Wire and entanglements are costly; soldiers who can cut wire go through.
- Trees, mud, water and slopes cost a little more; fires and known mines a lot.

The game lets soldiers walk over anything, and Wayfinder uses that so nobody is left stuck: a soldier held back for half a second gets a new path from where he stands, and one still held back after 2 seconds steps across, unless into a fire. When objects close off a destination completely, a soldier walks the best path there is and then crosses the rest.

Options (Mod Settings): Pathfinding, Pathfinding For Your Soldiers, Infantry Collision, Path Through Buildings, Building Walls And Cover, Fine Tuned Collisions, Safer Destinations, Solve Paths In The Background. Shift+F9 shows the grid.

Walls and cover: `structures.toml` draws the walls, windows and doors of the game's buildings, bunkers and ruins, so sight follows the picture (a wall blocks it, a window or door lets it through), and lays cover where a soldier stands beside a window, a pew, sandbags or a broken wall. **Building Walls And Cover** turns this on; it is off by default, leaving sight and cover in and around buildings to the game. Soldiers then use the doors. It takes effect at once, or when the game is unpaused.

Collision options:

- **Infantry Collision** (on): solid objects stop soldiers, who walk round them. Off, soldiers can cross anything, as in the game; paths still prefer to go round.
- **Fine Tuned Collisions**: a submenu with one switch per kind of object: Dragon's Teeth, Hedgehogs And Obstacles, Barricades, Low Walls, Fences, Palisades, Vehicles And Wagons, Cannons, Radar Bases, Stacks And Piles, Hay, Crates And Barrels, Tombs. On, that kind stops soldiers; off, they can cross it, and paths cross it only when going round is longer. Low Walls and Fences are off by default: maps lay them in lines across the field as cover to climb over. Vehicles go round every kind.
- **Path Through Buildings** (on): soldiers walk through buildings on the way, as in the game, and so take their cover. Off, paths go round buildings, and soldiers only enter the one they start in or are sent to.

Two ways to have your soldiers walk straight where you send them:

- **Pathfinding For Your Soldiers** off: your soldiers walk straight to the spot, as in the game, with no detour and no shifted destination. The enemy and allied AI still use pathfinding.
- **Direct Move** (hold X while giving a move order, rebindable under Keybinds, Wayfinder tab): that order is walked straight, through wire or anything else in the way. The next order given without the key uses pathfinding again.

Units keep well clear of fires: as far out as the game burns a soldier (a fire's size times 75 px, up to 150 px), plus a margin.

The game's steering decides what happens close by: a skilled soldier may go round wire where a green one walks into it, and a soldier standing in a fire steps out of it first. A Direct Move order is walked straight through everything but that. Vehicles follow their path unless the game's traffic is taking them round a building or another vehicle.

For other mods, the global `pathfinding`:

| Function | Does |
|---|---|
| `requestPathAsync(unit, startX, startY, goalX, goalY)` | Queues a path on the worker thread; the result is stored in `unit.pathQueue`. |
| `computePath(startX, startY, goalX, goalY, unit)` | Solves a path now, on the game's thread. |
| `findSafeDestination(wx, wy, unit)` | The nearest safe, walkable point. |
| `isWalkableWorld(wx, wy, unit, allowBuildingId)` | Whether a point can be walked on. |
| `needsDetour(x1, y1, x2, y2, unit)` | Whether a straight line is blocked. |
| `markDirty()`, `invalidateHazards()` | Rebuild the grid; also drop every unit's path. |
| `movesDirect(unit)` | Whether the unit walks its order straight (a player's soldier with the option off, or on a Direct Move order). |
| `fireRadius(fire)` | How far from a fire units are kept. |
| `SOLID_PLACEABLES` | The solid objects by the game's placeable names, each with a few boxes that follow its picture at size 10. |
| `solidBoxes(placeable)` | Those boxes for one object on the map, upright, `{ x1, y1, x2, y2 }`. |
| `COLLISION_KINDS` | The kinds of solid object, each with its option alias, default and placeable names. |
| `collides(name)` | Whether a placeable of that name stops soldiers, by the options. |

The grid's settings are fields on `pathfinding`: `CELL_SIZE` (16 px), `BODY_RADIUS` (8 px kept clear round solid objects), `VEHICLE_RADIUS` (16 for vehicles), `LOOKAHEAD`, `MARGIN_COST`, `VAULT_COST` (an object soldiers may cross), `BUILDING_COST` (a building's floor on a path through it), `CORRIDOR_MAX_COST`, `MAX_EXPANSIONS`, `NEAREST_SEARCH`, `UNSTICK_REPLAN` (0.5 s) and `UNSTICK_PASS` (2 s).

The mod keeps its state on units in `pathQueue`, `_pfGoalX`, `_pfGoalY` and `_pfRecheckTimer`.
