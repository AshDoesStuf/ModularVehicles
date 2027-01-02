--[[
	ComputerDocs
	The help shown beside the program editor, as plain data: pages of blocks.
	  { "head", text }  { "text", text }  { "term", name, meaning }  { "code", code, canAdd }
	docs/COMPUTER.md says the same things; change both together.
]]

return {
	{
		title = "Start",
		blocks = {
			{ "head", "What is it?" },
			{ "text", "A Computer reads your vehicle's sensors and works its controls for you. You write the instructions. It runs them many times a second while the vehicle is driven." },
			{ "head", "Your first program" },
			{ "text", "1. Add a Computer and a Speed Sensor to your vehicle." },
			{ "text", "2. Open the Properties tab (6), click the Computer, then press Edit program." },
			{ "text", "3. Type this, then press Save:" },
			{ "code", "show(\"speed\", speed)", true },
			{ "text", "4. Drive. A box on the left of the screen shows your speed." },
			{ "head", "Three ideas to know" },
			{ "term", "Read", "Names like speed tell you something. Each needs its sensor." },
			{ "term", "Set", "Writing throttle = 1 takes over that control." },
			{ "term", "Let go", "A control you don't set stays yours." },
			{ "head", "Good to know" },
			{ "text", "The full stop key (.) pauses every program. Use it if one misbehaves." },
			{ "text", "Programs run when you drive from the seat, by remote control, or with Keep running on. A build that can't be driven runs nothing." },
			{ "text", "You can only save while in build mode." },
		},
	},
	{
		title = "Sensors",
		blocks = {
			{ "text", "Add the sensor to the vehicle, then use its names in your program." },
			{ "head", "Altimeter" },
			{ "term", "altitude", "How high the Altimeter is in the world." },
			{ "term", "vspeed", "Climbing speed. Negative while falling." },
			{ "term", "height", "Distance to whatever is below (at most 2000)." },
			{ "head", "Speed Sensor" },
			{ "term", "speed", "Speed in any direction." },
			{ "term", "forward_speed", "Forward speed. Negative in reverse." },
			{ "term", "side_speed", "Sliding speed. Positive to the right." },
			{ "head", "Gyro Sensor (degrees)" },
			{ "term", "pitch", "Nose up is positive." },
			{ "term", "roll", "Right side down is positive." },
			{ "term", "pitch_rate, roll_rate, yaw_rate", "How fast you are turning, in degrees per second. Nose up and right are positive." },
			{ "head", "GPS" },
			{ "term", "x, z", "Where you are on the map." },
			{ "term", "heading", "Compass direction, 0 to 360. 0 faces -Z, 90 faces +X." },
			{ "head", "Range Finder" },
			{ "term", "range(1)", "Distance to what the Range Finder on port 1 faces. Gives its Max range (200 unless changed) when nothing is there. Set the port in Properties." },
			{ "head", "Radar" },
			{ "term", "target", "Distance to the nearest other vehicle in range, or -1 for none." },
			{ "term", "bearing", "Which way it is, in degrees. 0 ahead, positive to the right." },
			{ "term", "rise", "How much higher than the Radar it is." },
			{ "head", "No sensor needed" },
			{ "term", "time", "Seconds this program has been running." },
			{ "term", "dt", "Seconds since the last run." },
			{ "term", "mass", "Weight of the vehicle." },
			{ "term", "key_throttle, key_steer, key_elevator, key_rudder", "What you are pressing, from -1 to 1." },
		},
	},
	{
		title = "Controls",
		blocks = {
			{ "text", "Set these to drive. Values outside the limits are trimmed." },
			{ "head", "Driving" },
			{ "term", "throttle", "-1 to 1. Like holding S or W. Pushing against the way you roll brakes." },
			{ "term", "steer", "-1 left to 1 right. In the air it rolls." },
			{ "term", "brake", "true or false. This is the handbrake, so it needs a Handbrake module." },
			{ "term", "boost", "true or false. Needs a Turbo." },
			{ "head", "Flying" },
			{ "term", "lift", "0 to 1. Sets propeller and jet power directly." },
			{ "term", "elevator", "-1 nose down to 1 nose up." },
			{ "term", "rudder", "-1 left to 1 right." },
			{ "head", "Engine and gearbox" },
			{ "term", "gear", "Holds that gear (needs a Transmission). 0 is automatic." },
			{ "term", "power", "1 to 2. Extra engine thrust for wheels and tracks, but it builds heat." },
			{ "term", "ride_height", "-0.4 to 1.5 studs above (or below) normal. Wheels without a Strut only." },
			{ "term", "current_gear", "The gear in use. No sensor needed." },
			{ "term", "temperature", "Engine heat, 0 to 100. At 100 power drops until it cools to 50." },
			{ "head", "Launched drones" },
			{ "term", "command", "Any number. Sent to every drone this vehicle has launched." },
			{ "term", "orders", "On a drone: the last command from its carrier, 0 if none." },
			{ "term", "home_distance, home_bearing, home_rise, home_speed", "Where the carrier is and how fast it moves. home_distance is -1 with no carrier." },
			{ "term", "launched", "1 after a Release Bolt set to 'Release as vehicle' lets this go, else 0. No sensor needed." },
			{ "head", "Lights" },
			{ "term", "lights", "true or false. Headlights, tail lights, underglow and beacons." },
			{ "term", "beacon", "true or false. Flashes the Beacon on its own." },
			{ "head", "Parts" },
			{ "term", "joint(1)", "Where the joint in group 1 is: degrees for a Hinge or Motor, studs for a Piston. With several in the group, the one placed first answers. No sensor needed." },
			{ "term", "group(1, 1)", "Move joint group 1. The second number is -1 to 1, like holding its keys." },
			{ "term", "thruster(1, true)", "Fire the thrusters on key slot 1." },
			{ "term", "fire(1)", "Fire cannons on key 1. Only while you drive from the seat or by remote, with nobody in a gunner seat." },
			{ "term", "release(1)", "Fire release bolts on key 1." },
			{ "head", "Showing things" },
			{ "term", "show(\"name\", value)", "A line that stays on screen and updates. Up to 10." },
			{ "term", "print(\"text\", value)", "A message. Up to 6 lines." },
		},
	},
	{
		title = "Language",
		blocks = {
			{ "text", "Write one instruction per line. Lines starting with -- are notes." },
			{ "head", "Remembering things" },
			{ "code", [==[-- a variable keeps its value between runs
count = count + 1
show("runs", count)]==], false },
			{ "text", "A new variable starts at 0. You can't use a sensor, control or function name as a variable: x, speed and range are taken." },
			{ "head", "Decisions" },
			{ "code", [==[if speed > 50 then
  print("fast")
elseif speed > 20 then
  print("medium")
else
  print("slow")
end]==], false },
			{ "head", "Loops" },
			{ "code", [==[n = 0
while n < 3 do
  n = n + 1
  print(n)
end]==], false },
			{ "text", "The program already repeats by itself, so you rarely need a loop. A loop that never ends is stopped with an error." },
			{ "head", "Symbols" },
			{ "term", "+  -  *  /", "Maths. % is the remainder, ^ is a power." },
			{ "term", "==  ~=", "Equal, not equal." },
			{ "term", "<  <=  >  >=", "Smaller and bigger." },
			{ "term", "and  or  not", "Combine conditions." },
			{ "term", "..", "Join text." },
			{ "head", "Maths helpers" },
			{ "term", "clamp(v, low, high)", "Keep v between two limits." },
			{ "term", "abs  min  max  sign", "Size, smallest, largest, and -1, 0 or 1." },
			{ "term", "floor  ceil  round  sqrt", "Rounding and square root." },
			{ "term", "lerp(a, b, t)", "Part of the way from a to b." },
			{ "term", "wrap(angle)", "Turn any angle into -180 to 180." },
			{ "term", "sin cos tan asin acos atan2", "Trigonometry, in degrees." },
			{ "head", "Not included" },
			{ "text", "No local, for, functions, tables or +=." },
		},
	},
	{
		title = "Examples",
		blocks = {
			{ "text", "Press Add to put one in your program, then Save. Try one at a time." },
			{ "head", "Stop before a wall" },
			{ "text", "Needs a Range Finder facing forward (port 1) and a Speed Sensor." },
			{ "code", [==[ahead = range(1)
show("ahead", ahead)
if ahead < 30 and key_throttle > 0 then
  if forward_speed > 2 then
    throttle = -1
  else
    throttle = 0
  end
end]==], true },
			{ "head", "Cruise control" },
			{ "text", "Needs a Speed Sensor. Let go of W and S and it holds the speed. Press . to stop it." },
			{ "code", [==[wanted = 50
if key_throttle == 0 then
  throttle = clamp((wanted - forward_speed) * 0.1, -1, 1)
end]==], true },
			{ "head", "Hover" },
			{ "text", "Needs an Altimeter and upward propellers. If it settles too low, raise the 0.5." },
			{ "code", [==[goal = 50
lift = clamp(0.5 + (goal - altitude) * 0.02 - vspeed * 0.05, 0, 1)
show("altitude", altitude)]==], true },
			{ "head", "Follow the nearest vehicle" },
			{ "text", "Needs a Radar." },
			{ "code", [==[if target > 15 then
  steer = clamp(bearing / 45, -1, 1)
  throttle = 0.5
elseif target >= 0 then
  throttle = 0
  brake = true
end]==], true },
			{ "head", "Sweep a hinge back and forth" },
			{ "text", "Needs a Hinge in group 1." },
			{ "code", [==[if time % 4 < 2 then
  group(1, 1)
else
  group(1, -1)
end]==], true },
		},
	},
}
