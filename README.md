# Modular Vehicles (Roblox / Rojo)

Build a vehicle body, stick sockets and modules on it, and drive it. A car, a plane, or both at
once is just a matter of which modules you attach. FWD / RWD / AWD is a per-wheel flag.

> **Status: untested starter.** Written without access to Roblox Studio, so it has never been run.
> Expect some first-run bugs and treat every number in `Config.luau` / `Catalog.luau` as a starting point.

## Setup

1. Install [Rojo](https://rojo.space) and run `rojo serve` in this folder (or `rojo build -o ModularVehicles.rbxlx`).
2. Open a Baseplate place, connect the Rojo plugin, Play.

Rojo maps `src/shared` -> `ReplicatedStorage.Vehicles`, `src/server` -> `ServerScriptService.Vehicles`,
`src/client` -> `StarterPlayerScripts.Vehicles`.

## Controls

| Key | Action |
| --- | --- |
| B | Toggle build mode (the vehicle is anchored while you build) |
| Click | Place the selected item / remove / toggle a wheel flag |
| F | Get in and drive |
| W / S, A / D | Throttle and steering (A / D roll while airborne) |
| Z / X | Pitch up / down (vehicles with wings or propellers) |
| Q / E | Yaw left / right (driving) |
| Left Shift | Boost (needs a Turbo module) |
| Left Ctrl | Handbrake (needs a Handbrake module) |
| Y | Flip the vehicle upright |
| Q / E, R / T | **Build mode:** rotate the vehicle, raise / lower it |

All keys live in `Config.Keys`.

## Modules

| Module | What it does |
| --- | --- |
| Wheel | Real colliding wheel with a raycast spring and tyre model. Has `Driven` / `Steers` flags. |
| Engine | Adds to the shared power pool (thrust + top speed). Two engines = double thrust. |
| Transmission | Automatic gearbox (4 gears by default). Low gears pull hard, high gears run faster. Without one the engine drives the wheels directly at 75% force / 80% top speed (`Config.Drive.DirectDrive`). |
| Wing | Lift and drag from airspeed and angle of attack; stalls past ~16 degrees. |
| Propeller | Thrust along its axle (front or back mounted), fades with speed. |
| Jet Engine | Much more thrust than a propeller and keeps pushing at high speed. |
| Spoiler | Downforce that grows with speed squared: more grip at speed, a bit more drag. |
| Turbo | Hold Shift for +60% thrust; drains a tank and recharges. Stacks. |
| Handbrake | Hold Ctrl: non-steering wheels lock and lose grip, so the rear slides. |
| Off-road / Sport Spring | Softer / longer or stiffer / shorter suspension for the whole vehicle. Stacks. |
| Steering Servo | Wider steering angle (even at speed) and faster response. Stacks. |

## How building works

- **Body**: pick Small / Medium / Large. It spawns in front of you with a driver seat on top.
- **Sockets** can be placed on any vehicle surface. They are optional.
- **Modules** snap into a matching free socket. Aim at a bare surface instead and the socket is
  created for you (`Config.Build.AutoSocket`).
- **Mirror** also places a copy on the opposite side of the body, but only for items marked
  `Mirrorable` in the catalog (wheels and wings), so symmetric builds take half the clicks.
- **Moving the vehicle**: it is anchored in build mode, so use the *Move tool* (click the ground), Q / E to rotate,
  R / T to raise / lower it and see underneath.
- A module only counts if its weld chain leads back to the body. Remove a socket and its module goes with it.
- **Drivetrain** buttons set every wheel's `Driven` flag by axle position. The *Toggle Driven* and
  *Toggle Steers* tools override single wheels. Wheel tags (D / S) float over each wheel in build mode.

## Handling model

Per wheel (`Behaviors/Wheel.luau`): a raycast spring and damper sized from the vehicle's mass, plus a tyre.
Sideways force follows a slip-angle curve (it builds, peaks, then falls slightly once sliding), grip per unit
of load drops as a wheel gets heavier, and drive / braking / cornering share one friction circle. Across the
vehicle: anti-roll bars link left and right wheels on each axle, a load-biased differential sends more drive
force to the wheels with more weight on them, and the steered wheels use Ackermann geometry (inside wheel
turns more). Weight transfer under braking, acceleration and cornering falls out of the springs.

## Architecture

```
src/shared    pure data + geometry, used by both sides
  Config        every tunable number
  Catalog       bodies, sockets, modules (data only)
  Remotes       RemoteEvents, created on the server, awaited on the client
  ModuleFactory builds the Part for an item (real or ghost)
  Placement     "where does this go and is it legal?" - shared by ghost preview and server
  VehicleScan   finds the modules that are genuinely attached
  Drivetrain    FWD/RWD/AWD = Driven flag per wheel

src/server    authority
  Main.server   entry
  VehicleService  spawn / destroy / build mode / enter / reset
  BodyFactory     the empty vehicle (body, seat, FlightTorque)
  Assembly        attach and remove parts
  ModuleSetup     per-part setup (creates the VectorForce for wheels/wings/props)
  BuildService    remote handlers: type, ownership, range and rate checks

src/client    feel + physics
  Main.client     entry
  BuildController / BuildUI / Ghost / Markers   build mode
  DriveController -> VehicleSession   per-frame loop while seated
  Behaviors/      one module per Kind (Engine, Transmission, Wheel, Wing, Propeller)
  Flight, HUD
```

Physics runs on the driver's client (Roblox gives the seated player network ownership). The server
creates the `VectorForce` instances once; the client only writes their `Force` each frame.

## Adding a new module type

1. Add an entry to `modules` and `order` in `Catalog.luau` (its socket is generated automatically).
2. Add its `Kind` to `VehicleScan.KINDS`.
3. Write `src/client/Behaviors/YourThing.luau` with `prepare(ctx, parts)` and/or `step(ctx, part, dt)`.
   Modifier-style modules (spring, servo, turbo) just write fields onto `ctx`; defaults live in
   `resetModifiers` in `VehicleSession.luau`.
4. Require it in `Behaviors/init.luau` and add its Kind to `order` (modifiers before the wheels).
5. If it pushes the vehicle, add its Kind to `FORCE_KINDS` in `ModuleSetup.luau`.

## Tuning

- Car feels floaty or bouncy: `Config.Drive` (`SpringTravel`, `DampingRatio`).
- Slides too easily or too grippy: `Config.Drive.Friction`. Twitchy or lazy turn-in: `Config.Tyre.StiffnessB`.
  Leans too much in corners: `Config.Tyre.AntiRoll`. Too slow / too fast: engine `Thrust` / `TopSpeed` in `Catalog`.
- Plane won't take off or never stalls: `Config.Air` (`Density`, `LiftSlope`, `StallAngle`) and wing `Area`.
- Plane too twitchy or sluggish: `Config.Flight`.

## Known limitations

- Desktop mouse and keyboard only for building (no touch placement yet).
- The real wheel is a rigid, frictionless colliding part (bump stop, kerbs, walls). Spinning, steering and
  suspension droop are drawn by a client-side decoration (`WheelVisuals`), so they are cosmetic only.
  Other players' steering is estimated from the vehicle's yaw rate.
- Nothing stops parts overlapping each other; `MaxPartsPerVehicle` is the only cap.
- One vehicle per player, and only the owner can sit in it.
- No saving of builds yet.
