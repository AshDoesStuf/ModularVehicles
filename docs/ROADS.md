# Road Builder

A Studio plugin that lays roads through waypoints and shapes the terrain to fit them.

## Install

```
rojo build road-builder.project.json --plugin RoadBuilder.rbxm
```

This puts it straight into your Studio Plugins folder. Restart Studio (or reload plugins) and press
**Road Builder** in the Plugins tab. It doesn't need Rojo connected to run.

## Make a road

1. **New road**, then click the ground to drop waypoints. A yellow outline shows the road as you go
   (blue where it will be a bridge).
2. **Stop adding waypoints**, then drag points with Studio's Move tool. The outline follows.
3. **BUILD ROAD**. Change anything and press it again to rebuild. Ctrl+Z undoes a build.

| Control | What it does |
| --- | --- |
| Insert point after selected | Adds a point half way to the next one |
| Fixed height (selected) | The point turns blue and the road goes through its exact height: jumps, flyovers, tunnels |
| Width at selected point | Widens or narrows the road there; 0 uses the road's width |
| Style | Asphalt, Race (red and white curbs), Cobble, Dirt. All but Dirt get the game's `road` grip bonus |
| Smoothing | How much of the bumps in the ground are ironed out |
| Max slope % | Steepest climb. Fixed height points are allowed to break it |
| Corner banking | Tilts the outside of corners up |
| Bridge above gap of | A deeper drop than this gets a bridge with pillars instead of filled ground |
| Loop | Joins the last point to the first, for race tracks (needs 3 points) |
| Terrain | *Cut and fill* reshapes smooth terrain. *Sit on top* leaves it alone |
| Guard rails | Posts and a rail on bridges and beside big drops |
| Unbuild | Removes the road and puts the terrain back. Waypoints stay |

Delete a waypoint with the Delete key. To edit an old road, click any part of it with the panel open.

## Good to know

- **Close the panel before playtesting.** The waypoint balls are only hidden while it is closed.
- Hills taller than about 16 studs over the road become tunnels rather than open cuttings.
- Only smooth terrain is reshaped. Parts (such as a Baseplate) are followed but never cut.
- Rebuilding or unbuilding restores the terrain saved at the last build. **Terrain you painted or sculpted
  near the road after building is lost**, and where two roads cross, unbuild the newest one first.
- The saved terrain lives inside the road's model (`TerrainBackup`). Delete that folder to keep the
  reshaped ground for good.
- A road is many parts. For very long tracks, check performance.
