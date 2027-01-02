# Computer guide

The same guide is in the game, beside the program editor.

## Getting started

### What is it?

A Computer reads your vehicle's sensors and works its controls for you. You write the instructions. It runs them many times a second while the vehicle is driven.

### Your first program

1. Add a Computer and a Speed Sensor to your vehicle.

2. Open the Properties tab (6), click the Computer, then press Edit program.

3. Type this, then press Save:

```lua
show("speed", speed)
```

4. Drive. A box on the left of the screen shows your speed.

### Three ideas to know

| Name | What it does |
| --- | --- |
| `Read` | Names like speed tell you something. Each needs its sensor. |
| `Set` | Writing throttle = 1 takes over that control. |
| `Let go` | A control you don't set stays yours. |

### Good to know

The full stop key (.) pauses every program. Use it if one misbehaves.

Programs run when you drive from the seat, by remote control, or with Keep running on. A build that can't be driven runs nothing.

You can only save while in build mode.

## Sensors

Add the sensor to the vehicle, then use its names in your program.

### Altimeter

| Name | What it does |
| --- | --- |
| `altitude` | How high the Altimeter is in the world. |
| `vspeed` | Climbing speed. Negative while falling. |
| `height` | Distance to whatever is below (at most 2000). |

### Speed Sensor

| Name | What it does |
| --- | --- |
| `speed` | Speed in any direction. |
| `forward_speed` | Forward speed. Negative in reverse. |
| `side_speed` | Sliding speed. Positive to the right. |

### Gyro Sensor (degrees)

| Name | What it does |
| --- | --- |
| `pitch` | Nose up is positive. |
| `roll` | Right side down is positive. |
| `pitch_rate, roll_rate, yaw_rate` | How fast you are turning, in degrees per second. Nose up and right are positive. |

### GPS

| Name | What it does |
| --- | --- |
| `x, z` | Where you are on the map. |
| `heading` | Compass direction, 0 to 360. 0 faces -Z, 90 faces +X. |

### Range Finder

| Name | What it does |
| --- | --- |
| `range(1)` | Distance to what the Range Finder on port 1 faces. Gives its Max range (200 unless changed) when nothing is there. Set the port in Properties. |

### Radar

| Name | What it does |
| --- | --- |
| `target` | Distance to the nearest other vehicle in range, or -1 for none. |
| `bearing` | Which way it is, in degrees. 0 ahead, positive to the right. |
| `rise` | How much higher than the Radar it is. |

### No sensor needed

| Name | What it does |
| --- | --- |
| `time` | Seconds this program has been running. |
| `dt` | Seconds since the last run. |
| `mass` | Weight of the vehicle. |
| `key_throttle, key_steer, key_elevator, key_rudder` | What you are pressing, from -1 to 1. |

## Controls

Set these to drive. Values outside the limits are trimmed.

### Driving

| Name | What it does |
| --- | --- |
| `throttle` | -1 to 1. Like holding S or W. Pushing against the way you roll brakes. |
| `steer` | -1 left to 1 right. In the air it rolls. |
| `brake` | true or false. This is the handbrake, so it needs a Handbrake module. |
| `boost` | true or false. Needs a Turbo. |

### Flying

| Name | What it does |
| --- | --- |
| `lift` | 0 to 1. Sets propeller and jet power directly. |
| `elevator` | -1 nose down to 1 nose up. |
| `rudder` | -1 left to 1 right. |

### Parts

| Name | What it does |
| --- | --- |
| `joint(1)` | Where the joint in group 1 is: degrees for a Hinge or Motor, studs for a Piston. With several in the group, the one placed first answers. No sensor needed. |
| `group(1, 1)` | Move joint group 1. The second number is -1 to 1, like holding its keys. |
| `thruster(1, true)` | Fire the thrusters on key slot 1. |
| `fire(1)` | Fire cannons on key 1. Only while you drive from the seat or by remote, with nobody in a gunner seat. |
| `release(1)` | Fire release bolts on key 1. |

### Showing things

| Name | What it does |
| --- | --- |
| `show("name", value)` | A line that stays on screen and updates. Up to 10. |
| `print("text", value)` | A message. Up to 6 lines. |

## The language

Write one instruction per line. Lines starting with -- are notes.

### Remembering things

```lua
-- a variable keeps its value between runs
count = count + 1
show("runs", count)
```

A new variable starts at 0. You can't use a sensor, control or function name as a variable: x, speed and range are taken.

### Decisions

```lua
if speed > 50 then
  print("fast")
elseif speed > 20 then
  print("medium")
else
  print("slow")
end
```

### Loops

```lua
n = 0
while n < 3 do
  n = n + 1
  print(n)
end
```

The program already repeats by itself, so you rarely need a loop. A loop that never ends is stopped with an error.

### Symbols

| Name | What it does |
| --- | --- |
| `+  -  *  /` | Maths. % is the remainder, ^ is a power. |
| `==  ~=` | Equal, not equal. |
| `<  <=  >  >=` | Smaller and bigger. |
| `and  or  not` | Combine conditions. |
| `..` | Join text. |

### Maths helpers

| Name | What it does |
| --- | --- |
| `clamp(v, low, high)` | Keep v between two limits. |
| `abs  min  max  sign` | Size, smallest, largest, and -1, 0 or 1. |
| `floor  ceil  round  sqrt` | Rounding and square root. |
| `lerp(a, b, t)` | Part of the way from a to b. |
| `wrap(angle)` | Turn any angle into -180 to 180. |
| `sin cos tan asin acos atan2` | Trigonometry, in degrees. |

### Not included

No local, for, functions, tables or +=.

## Examples

In the game, press Add under an example, then Save. Try one at a time.

### Stop before a wall

Needs a Range Finder facing forward (port 1) and a Speed Sensor.

```lua
ahead = range(1)
show("ahead", ahead)
if ahead < 30 and key_throttle > 0 then
  if forward_speed > 2 then
    throttle = -1
  else
    throttle = 0
  end
end
```

### Cruise control

Needs a Speed Sensor. Let go of W and S and it holds the speed. Press . to stop it.

```lua
wanted = 50
if key_throttle == 0 then
  throttle = clamp((wanted - forward_speed) * 0.1, -1, 1)
end
```

### Hover

Needs an Altimeter and upward propellers. If it settles too low, raise the 0.5.

```lua
goal = 50
lift = clamp(0.5 + (goal - altitude) * 0.02 - vspeed * 0.05, 0, 1)
show("altitude", altitude)
```

### Follow the nearest vehicle

Needs a Radar.

```lua
if target > 15 then
  steer = clamp(bearing / 45, -1, 1)
  throttle = 0.5
elseif target >= 0 then
  throttle = 0
  brake = true
end
```

### Sweep a hinge back and forth

Needs a Hinge in group 1.

```lua
if time % 4 < 2 then
  group(1, 1)
else
  group(1, -1)
end
```

## Lights

- `lights`: true or false. Headlights, tail lights, underglow and beacons.
- `beacon`: true or false. Flashes the Beacon on its own.

## Launched drones

`launched` is 1 once a Release Bolt set to *Release as vehicle* has let this Computer's vehicle go, else 0.

### Follow anything

Needs a Radar. Set `style` to 1 for planes, cars and hovercraft, 2 for copters (fit a Tilt Limiter). `gap` is the distance to keep.

```lua
if launched == 1 then
  style = 1
  gap = 40
  if target < 0 then
    throttle = 0
    lift = 0.5
    steer = 0
    elevator = 0
  else
    far = target - gap
    turn = clamp(bearing / 60, -1, 1)
    steer = turn * 0.6
    rudder = turn * 0.5
    throttle = clamp(far / 40, 0, 1)
    if style == 1 then
      elevator = clamp(rise / 40, -0.4, 0.6)
      lift = clamp(0.55 + far / 100 + rise / 100, 0.3, 1)
    else
      elevator = clamp(-far / 60, -0.5, 0.4)
      lift = clamp(0.5 + rise / 50, 0.2, 0.9)
    end
  end
end
```

## Engine and gearbox

- `gear`: holds that gear (needs a Transmission). 0 is automatic.
- `power`: 1 to 2. Extra engine thrust for wheels and tracks, but it builds heat.
- `current_gear`: the gear in use.
- `temperature`: engine heat, 0 to 100. At 100 power drops until it cools to 50.
- `ride_height`: -0.4 to 1.5 studs above (or below) normal. Wheels without a Strut only.

## Drone orders

The meaning of each number is up to your programs.

- `command`: set on the carrier; sent to every drone it launched.
- `orders`: on a drone, the last command received (0 if none).
- `home_distance`, `home_bearing`, `home_rise`, `home_speed`: the carrier, seen from the drone. No sensor needed. `home_distance` is -1 with no carrier.
