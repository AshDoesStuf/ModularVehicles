# Modular Vehicles (Roblox / Rojo)

Build a vehicle out of blocks, bolt modules on anywhere, and drive it. Start from any block placed on your
floor and grow outwards on a grid, like Build a Boat for Treasure or Bad Piggies. A car, a plane, or both
at once is just a matter of which modules you attach. FWD / RWD / AWD is a per-wheel flag.

> **Status: untested starter.** Written without access to Roblox Studio, so it has never been run.
> Expect some first-run bugs and treat every number in `Config.luau` / `Catalog.luau` as a starting point.

## Setup

1. Install [Rojo](https://rojo.space) and run `rojo serve` in this folder (or `rojo build -o ModularVehicles.rbxlx`).
2. Open a Baseplate place, connect the Rojo plugin, Play.

Rojo maps `src/shared` -> `ReplicatedStorage.Vehicles`, `src/server` -> `ServerScriptService.Vehicles`,
`src/client` -> `StarterPlayerScripts.Vehicles`.

## Road builder

A Studio plugin for laying roads and race tracks through waypoints, shaping the terrain to fit:
see **[Road Builder](docs/ROADS.md)**.

## Redesigning the UI

Restyle and rearrange any screen in Studio: see **[docs/UI.md](docs/UI.md)**.

## Controls

| Key          | Action                                                              |
| ------------ | ------------------------------------------------------------------- |
| B            | Toggle build mode (the vehicle is anchored while you build)         |
| Click        | Place the selected item / remove / toggle a wheel flag              |
| G            | **Build mode:** cycle the part you are about to place through every way round (blocks can stand on end) |
| X            | **Build mode:** Remove tool; X again goes back to the part you were placing |
| Drag         | **Build mode, Remove tool:** draw a box; everything inside is removed when you let go (right-click cancels) |
| (button)     | **Build mode:** **Paint placed blocks**, then click a block or shape (or drag a box over several) to give it the material picked above it. Follows Mirror; V picks up a part's material |
| V            | **Build mode:** pick the part under the cursor (and its material) to place more of it |
| M            | **Build mode:** mirror on / off. Placing, removing, editing and the wheel flags all follow it |
| Shift + M    | **Build mode:** switch the mirror plane: left / right, front / back, up / down, 4-way |
| Mouse        | **Edit tool:** drag a part to move it, a cube to resize, a ring to rotate |
| F            | Get in and drive                                                    |
| U            | Open / close the **Garage**: your vehicles, new vehicles, blueprints |
| P            | Drive the active vehicle by **remote control** (needs an RC Receiver module; no seat needed); P again stops |
| H            | **Build mode:** next grid size (0.25 / 0.5 / 1 / 2 studs). Shift + H switches where the grid is anchored: the part you aim at, or the core |
| Alt (hold)   | **Build mode:** no grid: place and move parts exactly where the cursor is |
| W / S, A / D | Throttle and steering (A / D roll while airborne)                   |
| Z / X        | Pitch up / down (vehicles with wings or propellers)                 |
| Q / E        | Yaw left / right (driving)                                          |
| C            | Lock the throttle so you can let go of W (S or C again releases it) |
| Left Shift   | Boost (needs a Turbo module)                                        |
| Left Shift   | **On foot:** hold to sprint (while driving it is Boost, above)      |
| Left Ctrl    | Handbrake (needs a Handbrake module)                                |
| ;            | **Driving:** keep the vehicle running after you get out, on / off (see *Keep running* below) |
| 1 / 2 / 3    | **Driving or gunner seat:** hold to fire Cannons |
| J / L / '    | **Driving:** fire the Release Bolts set to that key |
| K            | **Driving:** couple to / release a trailer (needs a Tow Hitch module) |
| 0            | **Driving:** load / release a saved vehicle (needs a Loader module) |
| R / T        | **Driving:** move the hinges, motors and pistons in group 1 (G / H group 2, V / N group 3) |
| M            | **Driving:** group mode on / off. On: only the selected group moves (with R / T) |
| [ / ]        | **Driving, group mode:** select the previous / next group |
| 5            | **Build mode:** Groups tab. Pick a group number, then click hinges, motors and pistons to put them in it |
| 6            | **Build mode:** Properties tab. Click a part or drag a box over several (Shift adds), then change settings in the panel on the right. A setting only applies to the parts that have it |
| Y            | Flip the vehicle upright                                            |
| ,            | Open / close the Settings menu (the button next to Garage)          |
| (all keys)   | Driving and build keys can be changed in Settings; this table shows the defaults |
| Home           | **Driving:** look through the next Camera module, then back to the normal view |
| Q / E, R / T | **Build mode:** rotate the vehicle, raise / lower it                |
| Drag, scroll | **Build mode, Move tool:** drag the vehicle along the ground; scroll raises / lowers it while held |

All keys live in `Config.Keys`.

## Build zones

Each player gets their own area and can only build inside it.

1. In Studio, add a Part that covers one workshop's building space. Make it tall: its whole box is the zone.
2. In its Properties, under *Tags*, add `BuildZone`.
3. Name the zones `Workshop01`, `Workshop02`, ... (they are handed out in name order). Duplicate for each workshop.

The part is hidden and made non-solid when the game starts, so it can't double as the floor. Keep its top
below any roof. A child part or Attachment named `Spawn` sets where the owner appears. Set the server size
to 12 in the experience's settings. With no tagged parts at all, building works everywhere.

Walking out of your zone closes the build menu and its tools; walking back in brings it back as it was. **B** still
opens it from outside. A vehicle in build mode stays in build mode while you are away.

## Garage, blueprints and remote control

Press **U** (or the Garage button, top right) to open the Garage.

- **Teleport to workshop.** The button at the top of the Garage puts you back in your build zone, getting you out
of your seat first. Only you move; your vehicle stays where it is.
- **Several vehicles.** You can have `Config.Vehicles.MaxPerPlayer` (5) vehicles at once. One is the
  *active* one: the build tools, F, Y and Destroy all work on it. Click a vehicle in the Garage to make
  it active. The core buttons in the build palette still replace the active vehicle.
- **New vehicle.** Pick a core and press *Spawn vehicle*; turn *Driver seat* off for a vehicle that is
  only driven by remote control.
- **Blueprints.** In build mode, type a name and press *Save active vehicle*; click a saved blueprint
  to spawn a fresh copy (it is built part by part, so it has the same parts, sizes, settings, joint
  groups and drivetrain). Up to `Config.Vehicles.MaxBlueprints` (12) per player, kept in a DataStore.
  In Studio, turn on *Game Settings > Security > Enable Studio Access to API Services* or they only
  last until you leave (the Garage says so).
- **Remote control.** Press **P** (or *RC* next to a vehicle) to drive it without sitting in it: W / S
  throttle, A / D steer, and every other driving key as usual. Your character stands still and the
  camera follows the vehicle. P again, B (build mode) or F (get in) ends it; so does going further than
  `Config.Remote.MaxDistance` or dying.

## Loading vehicles

1. Build the vehicle to be carried, add a **Load Point** (on the main body, not on a joint's arm) and save it as a blueprint.
2. On the carrier, add a **Loader**. In the Properties tab (**6**) click it and pick that blueprint under
   *Vehicle to load*. A see-through box shows how much room it will take.
3. Drive the carrier and press **0** to load it, and **0** again to let it go.

The choice can only be changed in build mode, and what is loaded is the blueprint as it was when you left build
mode. You can have one loaded vehicle out at a time (held or released): delete it in the Garage to load the next.
A trailer's Loader can be worked from the tow vehicle through a Control Hitch: switch controls to the
trailer, then press **0**. Entering build mode while still holding it stows it. A blueprint with a Loader of its own can't be loaded.
Blueprints saved before the Load Point existed can't contain one, so add it and save again. A held vehicle adds
its weight to the carrier. To drive a released one, sit in it, or give it an RC Receiver.

## Materials

The **Material** button above the Blocks list picks what the next blocks and slopes are made of: Standard, Wood, Aluminium, Steel, Armour, Glass, Rubber or Ice. Each changes weight, strength, friction and bounce (`shared/Materials.luau`). Modules have no material. Blueprints remember it.

## Sloped blocks

*Wedge*, *Long Wedge*, *Low Wedge*, *Corner Wedge*, *Wedge Beam* and *Long Wedge Beam* (beams whose ends slope) are in the Blocks list, along with small, big and steep wedges, small and long corners, an inner corner, a quarter round and a half round. **G** turns them every way round, including tilted with a slanted face flat on the surface (a wedge beam becomes a diagonal brace). Rotating a placed one with the Edit tool pulls a slanted face flush onto a nearby surface when it gets within 20 degrees. and mirroring gives a true mirror image. They come in fixed sizes: the Edit tool can move and rotate them, but not resize or scale them. Nothing can be attached to a sloped face. The wedge beams are unions made when the server starts (`server/ShapeTemplates`).

## Modules

| Module                  | What it does                                                                                                                                                                                     |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Wheel                   | Real colliding wheel with a raycast spring and tyre model. Has `Driven` / `Steers` flags.                                                                                                        |
| Engine                  | Adds to the shared power pool (thrust + top speed). Two engines = double thrust.                                                                                                                 |
| Transmission            | Automatic gearbox (4 gears by default). Low gears pull hard, high gears run faster. Without one the engine drives the wheels directly at 75% force / 80% top speed (`Config.Drive.DirectDrive`). |
| Wing                    | Lift and drag from airspeed and angle of attack; stalls past ~16 degrees.                                                                                                                        |
| Propeller               | Thrust along its axle (front or back mounted), fades with speed.                                                                                                                                 |
| Jet Engine              | Much more thrust than a propeller and keeps pushing at high speed.                                                                                                                               |
| Thruster                | A small rocket that pushes the vehicle toward the face it is mounted on (its +X face is the nozzle) while its key is held. `Control` picks one of eight key slots (by default Num 8, 2, 4, 6, 7, 9, 1, 3, set in `Config.Thruster`; each player can rebind them in the Settings menu) and thrusters on the same key fire together; `Thrust` is the force. |
| Boat Motor              | Pushes toward the nose and steers, only while its propeller is under water. Needs no engine. Fit it low on the back. |
| Rudder                  | Turns the boat, more the faster it goes. Stacks. |
| Float                   | A very light pontoon that holds heavy builds up in water. Water drag (`Config.Water`) applies to any driven vehicle in water. |
| Spoiler                 | Downforce that grows with speed squared: more grip at speed, a bit more drag.                                                                                                                    |
| Turbo                   | Hold Shift for +60% thrust; drains a tank and recharges. Stacks.                                                                                                                                 |
| Handbrake               | Hold Ctrl: non-steering wheels lock and lose grip, so the rear slides.                                                                                                                           |
| Off-road / Sport Spring | Softer / longer or stiffer / shorter suspension for the whole vehicle. Stacks.                                                                                                                   |
| Hinge                   | A fixed base plus a round head that swings on a servo (hold the channel's keys, it holds its angle when you let go). Build onto the head and that part swings with it: flaps, doors, arms, folding wings. Limits and speed are attributes in `Catalog`. |
| Motor                   | Spins its head about the axis pointing out of the face it is on. Hold its keys to speed up (one key) or slow down and reverse (the other); it keeps spinning when you let go. Rotors, turrets, drive shafts. |
| Pivot                   | A free hinge: nothing drives it, so it swings under gravity and pushes, within its limits. Trailers, tails, swinging doors. `Friction` in `Catalog` is how hard it resists. |
| Piston                  | Pushes its head straight out of the face it is on (up to `MaxTravel` studs). Hold its keys to extend / retract; it holds its length when you let go. |
| Screw Piston            | A piston whose head also turns about its own axis while it extends / retracts (`SpinPerStud` degrees per stud in `Catalog`; 0 = plain piston). Augers, drills, screw jacks.|
| Slider                  | A free slide: its head runs along the base's X axis between `MinTravel` and `MaxTravel`, wherever gravity and pushes send it. |
| Strut                   | A sprung slide: its head is pushed out by a spring and compresses up to `Stroke` studs. Build a wheel (or anything) on the head and it rides on the spring instead of the wheel's own raycast spring. Properties: *Travel*, *Ride sag* (how far the weight it carries squeezes it, as a fraction of travel: lower = stiffer and higher) and *Damping*. See "Struts" below. |
| Passenger Seat          | A seat any player can sit on while you drive. Faces the way the part does (turn it with G when placing). It is switched off while you are building. It can be a co-op seat: see *Co-op seats*. |
| RC Receiver | Lets you drive the vehicle without sitting in it (`P`, or the Garage's RC button). Remote control is a module: no receiver, no remote. It works with or without a driver seat, so a vehicle can have both. `Range` (studs, 0 = no limit) is how far away you can stand; several receivers use the longest. |
| Camera | Looks out of the face it is mounted on (front face = forward view, back face = rear view). `Home` while driving cycles through your cameras and the normal view, from the seat, by remote control, or from a Passenger Seat with *Use cameras* on. `FieldOfView` is editable. |
| Steering Servo          | Wider steering angle (even at speed) and faster response. Stacks.                                                                                                                                |
| Swing Door / Sliding Door | A small base with a door panel on it. Walk up and press **E** to open or close it; it stays that way after you get out, and building closes it. **Open angle** / **Slide distance** and **Owner only** are in Properties. You can build onto the panel. |
| Tow Hitch               | A towing ball on a neck, pointing out of the face it is mounted on (back of a car, front of a trailer). Press **K** while driving: the nearest free hitch of your *other* vehicles is coupled to yours, and K again lets go. By default (the hitch's **Rope** property) it ties a slack rope: it reaches `Config.Hitch.RopeRange` (30 studs), needs no lining up, only pulls when tight (the **Slack** property adds length) and adds no stiffness, so a copter can hover with a car hanging from it. Untick Rope for a rigid drawbar and ball joint within `Config.Hitch.Range` (8 studs, balls must line up); the trailer then swings up to `SwingAngle` (80 degrees) and rolls up to `TwistLimit`, but the bar is stiff and acts as a lever on the tow vehicle. A trailer still in build mode is let go of its anchor when coupled. Entering build mode, flipping upright (Y) or removing a hitch releases it. A hitch can be fitted at both ends of a trailer to tow a chain. |
| Ball Hitch              | Ball and socket, no rope or bar: press **K** while stopped and your other vehicle is moved so the two hitch balls meet (within `Config.Hitch.SnapRange`). Fit them at the very ends of both vehicles so nothing overlaps. |
| Control Hitch           | A Ball Hitch for the tow vehicle that also lets you work the towed vehicle's hinges, motors, pistons, cannons, release bolts and Loader. **Backslash** switches those keys between your vehicle and the towed one. |
| Loader | Brings out one saved blueprint onto its top face while you drive, and holds it until released. Pick which in Properties (build mode only). **Turn it** spins the loaded vehicle. One per vehicle. See *Loading vehicles*. |
| Load Point | A blueprint needs one to be loadable. The face pointing away from its mount meets the Loader: put it on the belly to carry a vehicle on a deck, on the roof to hang it under a wing. Weightless. |
| Hydraulic Ram / Ram Mount | A real linkage: the ram pushes and pulls on the mount with the same **Link** number. Build a bed on a **Pivot**, put a mount under it and a ram on the frame below, then drive the ram with its group keys. |
| Ram (2-click) | The same ram and mount, placed together: click the base, then the part to push. No Link numbers to match; removing one end removes both. |
| Rope | Click two points. A rope ties them outside build mode and only pulls when tight (**Slack** in Properties), so it does something between parts that move apart, such as an arm on a joint and the frame. |
| Brace | Click two points to stretch a rigid beam between them at any angle (up to 32 studs). Both ends must be on the same side of a joint. |
| Stabilizer              | A weightless gyro for any vehicle: pulls it level (toward the horizon in the air, toward the ground under the wheels when driving, so it doesn't fight slopes) and damps its spin. Keys you hold take their axis back: Z / X for pitch, A / D for roll in the air, Q / E or steering for yaw. Eases off to half strength with every wheel down. `Strength` and `Damping` are editable in the Properties tab. Several add up, up to `Config.Stabilizer`. |

## Sensors and computers

Add a **Computer** and some sensors (Altimeter, Speed Sensor, Gyro Sensor, GPS, Range Finder, Radar), then write a short program that reads them and works the controls.

**[Computer guide](docs/COMPUTER.md)**: getting started, every reading and control, the language, and examples. The same guide is in the game beside the program editor.

The programs run on the driver's client in our own small interpreter (`shared/Program`), so they can't reach the game. Limits are in `Config.Computer`.

## How building works

- **Free building**: pick any part and click the floor of your zone. Parts that touch join into one build;
  there is no core, so any part can be removed, and pieces that come apart become builds of their own
  (up to `Config.Vehicles.MaxPerPlayer` started by hand). The grid and mirror planes go through the first
  part of a build.
- **Vehicles**: a build is a vehicle only with a **Driver Seat** (one per vehicle) or an **RC Receiver**.
  Anything else stays where it is when you leave build mode. The seat decides which way is forward.
  The Garage can still spawn a ready-made core.
- **Anything attaches to anything**: aim at any flat face of any part and click. Blocks and modules both
  work this way. Round parts (wheels, propellers) and the seat can't be built on.
- **Grid**: parts snap to the grid, and the face you aim at shows its lines. **H** cycles the size (`Config.Build.GridSizes`: 0.25 / 0.5 / 1 / 2 studs), **Shift + H** switches the anchor, and holding **Alt** turns the grid off while you hold it. With the **part** anchor (the default) the grid starts at the low corner of the part you aim at, so new parts line up with it even when it sits off the core's grid; with **core** it always starts at the core's low corner. A part only borrows its neighbour's grid along axes where that neighbour is a whole number of cells wide, which keeps mirrored copies symmetric. Parts a whole number of cells wide snap by their edges, so they sit flush against each other; anything else (a wheel) snaps its centre. The grid applies to placing, resizing, scaling, nudging and dragging, and blocks can be as small as `Config.Build.MinBlockSize` (0.25). Press **G** to cycle the part in hand through every way round (a beam can lie either way or stand on end).
- **Welds are a web**: a new part is welded to every part it touches, not just the one you aimed at.
  Remove a part and anything that is now cut off from the core falls off (it is deleted and you get a notice);
  anything still connected another way stays.
- **Mirror** (**M** turns it on / off, **Shift + M** switches plane) repeats what you do on the matching part
  on the other side: placing, removing, editing blocks, and the wheel _Driven_ / _Steers_ flags. The planes
  run through the core: left / right (the default), front / back, up / down, or 4-way (left / right and
  front / back together, so four of everything). A copy goes onto the part that mirrors the one you aimed
  at, found by position and size rather than by looking at the mirrored spot. If the build isn't symmetric
  there, that copy is skipped and you get a notice. Only items marked `Mirrorable` in the catalog (blocks,
  wheels and wings) are placed or removed in pairs, and anything sitting on a plane isn't duplicated.
- **Editing blocks**: pick the _Edit block_ tool and click a block. Drag one of its face handles to resize
  it along that axis (in whole studs, `Config.Build.MinBlockSize`..`MaxBlockSize`, the opposite face stays
  put). The rings and _Rotate X / Y / Z_ buttons turn any part (modules too) around that vehicle axis by the _Snap_ angle (X across, Y up,
  Z along), and _Scale x2_ / _x1/2_ (or `]` / `[`) double or halve all three sizes. Rotating and scaling keep
  the block stuck to the neighbour it is mostly attached to and grow away from it. Mirror applies the same
  edit to the twin blocks. An edit is rejected (and undone) if the block would hit another
  part, or if it would cut parts off from the core. Only blocks can be edited, not the core, wheels or other
  modules.
- **Keep running.** Normally a vehicle stops being driven the moment you leave its seat (or end remote
  control): rotors spin down, the stabilizer lets go, a locked throttle is released. Press **;** while
  driving (`Config.Keys.KeepRunning`) to turn *Keep running when out* on for that vehicle: after you get out
  your client keeps simulating it with neutral controls, so a copter holds its hover (the hover trim keeps
  working), the stabilizer keeps levelling, and a locked throttle (C) keeps pushing. Press ; again, from the
  seat or while standing next to it, to turn it off. It also ends when you drive another vehicle (only the
  one you drove last keeps running) or the vehicle goes into build mode. Hinge keys do nothing while you are
  out, and joints return to rest. The server keeps you as the physics owner meanwhile (`KeepRunning`).
- **Weightless**: in the Properties tab (6) every block and module has a Weightless switch. A weightless part adds no mass, so it doesn't change the vehicle's weight, centre of mass or handling, but it still collides and stays welded. Good for cameras, antennas, trim and decoration. It has no effect on the head of a joint (hinge, motor, ...), only on its base.
- **Moving the vehicle**: it is anchored in build mode, so use the _Move tool_ (**4**). Point at the vehicle and it is
  outlined; hold the left button on it and drag it across the ground, and use the scroll wheel to raise / lower it
  while you hold it. Q / E rotate it, R / T raise / lower
  it in steps. The server does the moving (`TransformVehicle`), so it stays anchored.
- A module only counts if it is in the same physics assembly as the core.
- **Group mode** (driving, **M**): normally groups 1 to 3 move on their own key pairs, all at once. In group mode only the selected group moves, with **R / T**, and **[** / **]** (or clicking a row in the panel on the right) pick the group. That is also the way to reach groups 4 to 8. Rows show what each group holds and which keys it uses.
- **Joint groups**: every hinge, motor and piston belongs to one of 8 groups (`Config.Channels.Count`). Open the *Groups* tab (**5**), pick a group number and click joints to put them in it; Mirror applies to their twins. A coloured tag (G1..G8) floats over each joint while building. New joints start in group 1.
- **Properties**: open the _Properties_ tab (**6**) and click a module (a joint's moving head counts as its base).
  The panel on the right lists its settings: type a value, or use the **-** / **+** buttons (on / off settings are one
  button). The server clamps every value to the range in `Properties.luau`, so the numbers can't leave sensible
  limits. _Reset to defaults_ puts the module back to its `Catalog` numbers and hands a wheel's _Driven_ / _Steers_
  back to the drivetrain buttons. Covered: engines, transmissions, wings, propellers and jets, spoilers, turbos,
  handbrakes, springs, servos, wheel flags and every joint (group, limits, speeds, friction). Blocks and the seat have
  nothing to adjust, and a wheel's `Radius` is left out because it has to match the wheel's size. Mirror applies a
  change to the twin parts, for the items marked `Mirrorable` (wheels, wings and joints). A joint rests at 0 while you
  build, so its limits always straddle 0 (low limit 0 or less, high limit 0 or more), and a hinge's or piston's speed
  tops out at what its servo can follow (`Config.Joints`). Settings change only while building.
- **Drivetrain** buttons set every wheel's `Driven` flag by axle position. Axles are measured from the
  vehicle's centre of mass and re-worked out whenever you add or remove a part. The _Toggle Driven_ and
  _Toggle Steers_ tools override single wheels (those wheels are then left alone). Wheel tags (D / S) float
  over each wheel in build mode.

## Co-op seats

In build mode, open the Properties tab, click a Passenger Seat and turn on what its sitter controls: *Run thrusters*, *Move joints* (hinges, motors, pistons), *Use hitch*, *Fire weapons* and / or *Fire release bolts*. While somebody sits there, those are theirs and not the driver's; with the seat empty the driver has them as usual. The sitter uses their own thruster bindings, the joint keys and group mode. Somebody else's inputs only do something while the owner drives (or the vehicle is set to *Keep running when out*), because the owner's client simulates it. Sitting in a co-op seat of your own vehicle runs it too, so you can try a seat alone. Anyone can sit in a Passenger Seat, so anyone who does gets its controls.

*Fire weapons* and *Fire release bolts* work whether or not the vehicle is being driven. While somebody sits in such a seat, the owner can't use them.

**Seat keys.** Under the switches, a seat lists a key for each thing its sitter can do with this vehicle. Click one and press a key; Backspace goes back to *Default*, which means whatever the sitter has bound in Settings. Seat keys are saved in blueprints. W / A / S / D and the arrows can be used; Space, I, O, Esc, / and the menu keys can't. In group mode the selected group moves with the group 1 keys.

*Use cameras* lets the sitter press `Home` to cycle through the vehicle's Camera modules. The driver keeps them too: each player has their own view, and the vehicle doesn't have to be being driven.

## Settings menu

The **Settings** button sits next to **Garage** (key `,`, `Config.Keys.Settings`); only one of the two panels is open at a time. Every switch is one entry in `shared/Settings.luau`.

- **Vehicle switches** act on the vehicle you are sitting in, else your active one, and are remembered per vehicle: *Keep running when out*, *Stabilizer* (off = Stabilizer modules do nothing), *Hover assist* (rotor craft trim themselves into a hover), *Self-levelling* (gentle roll / rotor levelling in the air). *Players add weight* (on by default; off = players sitting in the driver's or a passenger seat add no mass to the vehicle and players standing on it don't press it down, while anyone can still stand and walk on top).
- **Personal switches** live on your client until you leave: *Control hints*, *Driving readout*, *Sprint on foot*, *Sound & effects*.
- **Thruster keys**: rebind any of the eight thruster slots (for keyboards without a numpad). Click a slot and press a key; Backspace cancels. These are saved between sessions (in Studio, this needs *Enable Studio Access to API Services*).

To add a switch, put an entry in `Settings.Vehicle` (or `Settings.Client`), then make the code it is about obey it: `Settings.get(vehicle, "YourKey")` for a vehicle switch, or an applier for it in `APPLY` in `client/SettingsMenu.luau` for a personal one. The menu, the server check and the defaults all come from that one entry.

## Sound and effects

`client/VehicleEffects.luau` adds feedback to the vehicle you drive (or keep running), all from numbers the physics already works out, so it costs the server nothing:

- **Exhaust flames** on every firing thruster and jet, out of the nozzle. **Tyre smoke** at the ground contact of every sliding wheel (sideways slide, locked brakes, hard launches). These need no assets.
- **Sounds**: an engine note pitched by revs (speed against the current gear's top speed), a propeller / jet note from the throttle level, a thruster loop and a tyre skid loop. **None are set by default**: put asset ids (`rbxassetid://...`) in `Config.Effects.Sounds` (`Engine`, `Rotor`, `Thruster`, `Skid`); an empty id leaves that sound out. Engine, Rotor and Thruster should be seamless loops.
- Everything is tuned in `Config.Effects` and can be switched off per player in the Settings menu (*Sound & effects*), or for everyone with `Config.Effects.Enabled`.
- Effects exist on the driver's client only: other players don't see or hear them.

`client/Feedback.luau` adds screen feedback, with no assets needed (tuned in `Config.Feedback`, off with *Sound & effects*):

- **Impacts.** When the vehicle you are in takes damage, the camera shakes and the screen flashes red. Drivers, passengers and remote drivers all get it.
- **Hit marker** when your cannons or warheads damage somebody else's vehicle.

Cannons also give off a muzzle flash that everyone sees.

**One-off sounds** for placing, removing, painting, cannon fire, explosions, crashes and hit markers are listed in `Config.Effects.Sounds`, with volume and pitch in `Config.Effects.OneShots`. They use files that ship with Roblox; swap in your own asset ids, or `""` for silence. All but the hit marker are played by the server (`server/Sounds`) for everyone nearby.

## Struts

A **Strut** is a joint like the Slider, but with a spring in it. Mount it on a face, build a wheel (or a hinge with a wheel on it, for steering) onto its head, and that wheel is suspended by the strut instead of by the wheel's own raycast spring:

- The wheel rests on the ground itself; the strut's spring carries it. The wheel's script only adds the drive, brake and sideways force, and grips with the load the strut is pushing with.
- Each time building ends, the server sizes every strut's spring (`Hinges.tuneStruts`) so the weight it carries squeezes it by *Ride sag* of its *Travel*. It shares the vehicle's weight with the other struts and the wheels fixed to the body by the same lever rule the wheels use (a support nearer the centre of mass carries more).
- Because rest is fully extended, a strut vehicle rides lower than it was built by `Travel x Sag` studs.
- Anti-roll bars only act on ordinary wheels. Off-road / Sport Springs only change ordinary wheels' travel; a strut's own *Damping* is set on the strut.
- Tuning knobs for all struts are in `Config.Strut`.

## Destructible objects

In Studio, add the `Destructible` tag to any Part or Model (crates, fences, walls, signs). Vehicles smash it by
driving into it fast enough, cannon shells and warheads wear its health down, and it comes back after a while.
In a Model every part breaks on its own, so tag the building once and
split big walls into several parts. Anchored builds work best: what is left stays standing.

Attributes on a part or a model above it (all optional, defaults in `Config.Destructibles`): `Health`, `RamSpeed` (studs/s),
`RespawnTime` (seconds, 0 = never).

## Crash damage and repair

Out of build mode, a vehicle takes damage in crashes (`server/Damage.luau`, tuned in `Config.Damage`). The server watches the driver's speed; a sudden push from something solid (a wall, a landing, another vehicle) hurts the parts that touched it on the side the push came from. A part's health is its volume times `HealthPerVolume`, scaled by its kind (wheels are tougher, wings and propellers weaker). At 0 health a part is destroyed, and a hit harder than a part's weld strength snaps it off along with whatever hung only from it. The core and the driver's seat never take damage.

- **You can see it.** Parts darken as their health falls and smoke once it is low (`Config.Damage.Visuals`). This is drawn on every client from the parts' `Health` attribute, so everyone sees every vehicle's damage. While you drive a damaged vehicle an **Integrity** bar above the speed readout shows how much of the vehicle's total health is left; parts that came off count as lost.
- **You can repair it.** Going back into build mode (the workshop) restores every damaged part to full health (`Config.Damage.RepairInBuild`). Parts that were destroyed or broke off are gone: place them again while building. `Damage.repair(vehicle)` is the same thing, for a future repair tool.

## Handling model

Per wheel (`Behaviors/Wheel.luau`): a raycast spring and damper, plus a tyre. The vehicle's weight is shared
between wheels by how close each is to the centre of mass (the lever rule), so lopsided builds still sit level.
Sideways force follows a slip-angle curve (it builds, peaks, then falls slightly once sliding), grip per unit
of load drops as a wheel gets heavier, and drive / braking / cornering share one friction circle. Across the
vehicle: anti-roll bars link left and right wheels on each axle, a load-biased differential sends more drive
force to the wheels with more weight on them, and the steered wheels use Ackermann geometry (inside wheel
turns more). Weight transfer under braking, acceleration and cornering falls out of the springs.

## Flight model

Wings and engines push the vehicle at their own position (`Behaviors/Wing`, `Behaviors/Propeller`); the
Z / X / Q / E / A / D keys add control torque on top (`Flight.luau`). Three things keep pitch tame:

- **Damping**: pitch is always damped, also while the wheels are down. Pitch has no minimum authority on the
  ground, so a plane can't rotate until it has airspeed.
- **Pitch trim** (`PitchTrim.luau`): cancels the pitching moment of wing lift and engine thrust about the centre
  of mass, so it doesn't matter whether the wings ended up ahead of or behind it. Without this a heavy tail
  engine can put the wings ahead of the centre of mass, and the plane then pitches itself over backwards.
- **Stability** (`AeroStability.luau`): a weathervane pull toward the direction of travel, stronger the faster
  you go. Holding the pitch key settles at a steady angle of attack instead of rotating forever. The same
  idea sideways (`YawStability`, plus always-on `YawDamping`) keeps a plane straight on the ground: with the
  wheels all in front of the centre of mass and the engine pushing from behind it would otherwise swing its
  tail round and spin out. A rear wheel also fixes that, and is worth adding to any plane.

Tuning, all in `Config.Flight`: `WingTrim` / `ThrustTrim` (0 turns the trim off), `PitchStability` (0 turns it
off; higher = nose follows the flight path harder), `PitchDamping`.
Torques use a crude inertia (`mass * InertiaRadius^2`), so a very long plane may want a larger `InertiaRadius`
to feel as damped as a short one.

## Architecture

```
src/shared    pure data + geometry, used by both sides
  Config        every tunable number
  Catalog       cores, blocks, modules (data only)
  Grid          snapping helpers for the build grid
  Remotes       RemoteEvents, created on the server, awaited on the client
  Settings      the switches in the Settings menu (data) and Settings.get
  ModuleFactory builds the Part for an item (real or ghost)
  Placement     "where does this go and is it legal?" (face, grid, overlap) - shared by ghost preview and server
  Mirror        twin lookup and mirrored placements for the mirror planes - shared by ghost preview and server
  VehicleScan   finds the modules that are genuinely attached
  RemoteLink    "may this vehicle be remote controlled, and from how far?" (needs an RC Receiver)
  Properties    which settings of each module can be edited, and their ranges - shared by the panel and the server
  Drivetrain    FWD/RWD/AWD = Driven flag per wheel, axles from the centre of mass

src/server    authority
  Main.server   entry
  VehicleService  each player's vehicles (several, one active): spawn / select / destroy / build mode / enter / remote control / reset
  GarageService   remote handlers for the Garage: select, blueprints, remote control; sends the Garage its state
  Blueprint       a vehicle <-> plain data (serialize / restore)
  BlueprintStore  each player's saved blueprints, in a DataStore
  BodyFactory     the empty vehicle (core, seat, FlightTorque)
  Assembly        attach (weld to every touching part) and remove (drop what comes loose)
  BlockEditor     resize / rotate / scale a block, with overlap + connectivity checks and rollback
  PropertyEditor  validate and apply a settings change (and its mirror twins); Hinges.refresh re-applies joint limits
  ModuleSetup     per-part setup (creates the VectorForce for wheels/wings/props)
  KeepRunning     the per-vehicle "keep running when I get out" switch (physics ownership)
  RiderMass       the per-vehicle "players add weight" switch, seated half (seated characters made Massless while it is off)
  Hitches         Tow Hitch: couple / release two of a player's vehicles (rope or drawbar + ball joint; HitchLinks builds them)
  BuildService    remote handlers: type, ownership, range and rate checks

src/client    feel + physics
  Main.client     entry
  BuildController / BuildUI / Ghost / Markers   build mode
  EditTool        selected block, face handles, edit requests
  GridState / GridOverlay   the grid in use (size, anchor, Alt = free) and the lines drawn on the aimed face
  Inspector / PropertiesPanel   Properties tab: the selected module, and the panel of its settings
  DriveController -> VehicleSession   per-frame loop while seated or remote controlling
  RemoteControl   driving without a seat: asks the server, frees the character, points the camera
  Garage          the panel: vehicles, new vehicle, blueprints
  Behaviors/      one module per Kind (Engine, Transmission, Wheel, Wing, Propeller)
  Flight          attitude control; PitchTrim and AeroStability are its two pitch helpers
  RemoteControl / CameraView   remote driving (RC Receiver) and looking through Camera modules
  StandingLoad    the standing half of the "players add weight" switch (cancels the push of your weight on a vehicle)
  VehicleEffects  engine / thruster sounds, exhaust flames and tyre smoke for the vehicle you drive (Config.Effects)
  DamageVisuals   darkened, smoking damaged parts on every vehicle, and the Integrity bar while you drive one
  HUD
```

Physics runs on the driver's client (Roblox gives the seated player network ownership). The server
creates the `VectorForce` instances once; the client only writes their `Force` each frame.

## Adding a new module type

1. Add an entry to `modules` and `moduleOrder` in `Catalog.luau`. (A plain block only needs an entry in `blocks` and `blockOrder`.)
2. Add its `Kind` to `VehicleScan.KINDS`.
3. Write `src/client/Behaviors/YourThing.luau` with `prepare(ctx, parts)` and/or `step(ctx, part, dt)`.
   Modifier-style modules (spring, servo, turbo) just write fields onto `ctx`; defaults live in
   `resetModifiers` in `VehicleSession.luau`.
4. Require it in `Behaviors/init.luau` and add its Kind to `order` (modifiers before the wheels).
5. If it pushes the vehicle, add its Kind to `FORCE_KINDS` in `ModuleSetup.luau`.
6. To make its numbers editable in the Properties tab, add its Kind and entries to `BY_KIND` in `Properties.luau`
   (attribute name, label, range, step). A setting the module's behaviour reads once, when it is built, also needs
   re-applying when it changes: see `Hinges.refresh`.

## Tuning

- Car feels floaty or bouncy: `Config.Drive` (`SpringTravel`, `DampingRatio`).
- Slides too easily or too grippy: `Config.Drive.Friction`. Twitchy or lazy turn-in: `Config.Tyre.StiffnessB`.
  Leans too much in corners: `Config.Tyre.AntiRoll`. Too slow / too fast: engine `Thrust` / `TopSpeed` in `Catalog`.
  Engine `Thrust` is a plain force that doesn't scale with weight, so a heavy build wants more engines. Heavy build
  won't climb: add engines or a transmission (low gears pull hardest).
- Plane won't take off or never stalls: `Config.Air` (`Density`, `LiftSlope`, `StallAngle`) and wing `Area`.
- Plane too twitchy or sluggish: `Config.Flight`.
- Stabilizer too weak, too stiff, or fights the wheels: `Config.Stabilizer` (`GroundFactor` is how much strength it keeps with every wheel down; `MaxAccel` caps it), or edit the module's `Strength` / `Damping`.

## Known limitations

- Desktop mouse and keyboard only for building (no touch placement yet).
- The real wheel is a rigid, frictionless colliding part (bump stop, kerbs, walls). Spinning, steering and
  suspension droop are drawn by a client-side decoration (`WheelVisuals`), so they are cosmetic only.
  Other players' steering is estimated from the vehicle's yaw rate.
- Joints (hinge, motor, pivot, piston, slider): Servos and motors go back to rest when you leave the seat (the server's copy is never told the angle), while free joints (pivot, slider) stay wherever they end up. Parts on an arm never collide with the rest of the vehicle, only with the world. Only groups 1 to 3 have their own keys (`Config.Keys.Hinge`).
- Only box-shaped blocks for now (no wedges or curves), parts are placed in quarter turns (the Edit tool can then turn them to other angles), and nothing can be attached to a tilted face.
- Crash damage (see "Crash damage and repair"): repair restores the health of surviving parts only. Parts that were destroyed or snapped off in a crash are not brought back; place them again in build mode.
- Tow Hitch: you can only couple your own vehicles to each other, one coupling per hitch ball, and the tow vehicle has to be the one you are driving. The driver's client is given the trailer's physics too (`Hitches` sets its network owner), but this is untested: if a trailer jitters, that is the first place to look. A trailer's mass isn't in the HUD, the suspension or the flight inertia of the tow vehicle: a copter towing a car feels its full weight as a pull, so it needs enough throttle and thrust for both.
- The Stabilizer works through the same per-frame driving loop as everything else, so it only acts while someone is driving (seated or by remote control). An empty vehicle isn't held level. It levels pitch and roll only (no heading hold), and it has no on / off key yet: remove the module to fly without it.
- `MaxPartsPerVehicle` (200) caps the part count. Very big builds will also be heavy for the physics.
- Only the owner can sit in the driver's seat or drive by remote control; other players can sit on Passenger Seats.
- Blueprints can only be saved in build mode, and are rebuilt by placing their parts again in the order they were first placed, so a part that was held up only by one that has since been removed from the Catalog is welded to the core (or its arm) instead.
- Remote control reads the keyboard only (no gamepad stick or touch yet), and other players see your propellers at a steady speed rather than your throttle.