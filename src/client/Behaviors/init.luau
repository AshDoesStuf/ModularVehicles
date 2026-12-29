--[[
	Behaviors
	One small module per module Kind. A behaviour can define any of:

	  prepare(ctx, parts)    once per frame, before any part steps (aggregate, raycast, ...)
	  step(ctx, part, dt)    once per frame per part (apply forces)

	`order` is the order they run in. Modifiers that other behaviours read (engine, transmission,
	spring, servo, handbrake, turbo) come first; the wheels use what they produced.
	To add a new module Kind: write Behaviors/MyThing.luau, require it here and add its Kind to
	`order` (and to VehicleScan.KINDS).
]]

local Propeller = require(script.Propeller)
local Stabilizer = require(script.Stabilizer)
	local Thruster = require(script.Thruster)


local Behaviors = {
	order = {
		"engine", "transmission", "spring", "servo", "handbrake", "turbo",
		"wheel", "track", "hoverpad", "stabilizer", "limiter", "wing", "propeller", "jet","thruster", "spoiler", "hinge", "motor", "piston", "ram",
	},

	engine = require(script.Engine),
	transmission = require(script.Transmission),
	spring = require(script.Spring),
	servo = require(script.Servo),
	handbrake = require(script.Handbrake),
	turbo = require(script.Turbo),
	wheel = require(script.Wheel),
	track = require(script.Track),
	hoverpad = require(script.Hoverpad),
	limiter = require(script.Limiter),
	stabilizer = Stabilizer, -- after the wheels: it reads where they touch the ground
	wing = require(script.Wing),
	propeller = Propeller,
	jet = Propeller, -- a jet is a propeller with more thrust and a much higher MaxSpeed
	thruster = Thruster,
	spoiler = require(script.Spoiler),
	hinge = require(script.Hinge),
	motor = require(script.Motor),
	piston = require(script.Piston),
	ram = require(script.Ram),
}

return Behaviors