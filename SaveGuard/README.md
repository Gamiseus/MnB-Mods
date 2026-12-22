# SaveGuard

For Mud and Blood before 1.0. On 1.0 and later it does nothing, and you can remove it: the game keeps its saves small and loadable itself.

Takes over the game's save serializer (`includes/ser.lua`) with one that writes the same format and leaves out what a save does not need: particles, floating text, cues, clouds, and combat litter among the decals (casings, blood). Map decals such as mud, dirt and trenches are kept.

Saves from very long battles stay small, load faster, and no longer fail with `main function has more than 65536 constants`.

SaveGuard 1.0.1 and older also run on 1.0, where a battle saved with them does not load. Update to 1.0.2, or remove the mod.
