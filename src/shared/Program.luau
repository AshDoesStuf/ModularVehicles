--[[
	Program
	The small language a Computer module runs. It looks like a cut-down Lua, but it is our own
	interpreter: a program can only reach the names listed here and whatever the host hands it, so it
	can't touch the game, and it can't hang it (every tick has a step budget).

	  Program.compile(source)          -> program, or nil and a message ("line 3: ...")
	  program:run(host, vars)          -> true, or false and a message
	      host.read(name)              a sensor reading (Program.INPUTS)
	      host.write(name, value)      a control (Program.OUTPUTS)
	      host.readOutput(name)        what this program has set a control to so far this tick
	      host.call(name, args)        a host function (Program.HOST_FUNCTIONS)
	      vars                         the program's own variables, kept between ticks by the caller

	Syntax:
	  x = expression
	  if a then ... elseif b then ... else ... end
	  while a do ... end
	  name(arg, ...)
	  -- comment
	Operators: or, and, not, == ~= < <= > >=, .. (join text), + - * / %, unary -, ^
	Values: numbers, "text", true, false. Angles are in degrees.

	A variable that is assigned anywhere in the program reads as 0 until it is first set. A name that
	is never assigned and isn't built in is reported when compiling, so typos don't pass silently.

	Errors raised while running are strings of the form "line N: message".
]]

local Config = require(script.Parent.Config)

local Program = {}
Program.__index = Program

local MAX_DEPTH = 40 -- nesting of blocks and brackets
local MAX_ARGS = 8

-- Readings a program may use: name -> what it is (also the in-game help)
Program.INPUTS = {
	altitude = true, vspeed = true, height = true, -- Altimeter
	speed = true, forward_speed = true, side_speed = true, -- Speed Sensor
	pitch = true, roll = true, pitch_rate = true, roll_rate = true, yaw_rate = true, -- Gyro Sensor
	x = true, z = true, heading = true, -- GPS
	target = true, bearing = true, rise = true, -- Radar
	time = true, dt = true, mass = true, launched = true, current_gear = true, temperature = true, orders = true,
	home_distance = true, home_bearing = true, home_rise = true, home_speed = true, -- always there
	key_throttle = true, key_steer = true, key_elevator = true, key_rudder = true,
}

-- Controls a program may set
Program.OUTPUTS = {
	throttle = true, steer = true, elevator = true, rudder = true, lift = true,
	brake = true, boost = true,
	gear = true, power = true, ride_height = true, command = true,
	lights = true, beacon = true,
}

-- Functions the game provides: name -> { fewest, most } arguments
Program.HOST_FUNCTIONS = {
	print = { 0, MAX_ARGS },
	show = { 2, 2 },
	range = { 0, 1 },
	joint = { 1, 1 },
	group = { 2, 2 },
	thruster = { 2, 2 },
	fire = { 1, 1 },
	release = { 1, 1 },
}

local function degrees(fn)
	return function(a)
		return math.deg(fn(a))
	end
end

-- Pure maths, done here: name -> { fewest, most, function }. All take and return numbers.
local MATH = {
	abs = { 1, 1, math.abs },
	floor = { 1, 1, math.floor },
	ceil = { 1, 1, math.ceil },
	round = { 1, 1, function(a)
		return math.floor(a + 0.5)
	end },
	sqrt = { 1, 1, math.sqrt },
	sign = { 1, 1, function(a)
		return if a > 0 then 1 elseif a < 0 then -1 else 0
	end },
	sin = { 1, 1, function(a)
		return math.sin(math.rad(a))
	end },
	cos = { 1, 1, function(a)
		return math.cos(math.rad(a))
	end },
	tan = { 1, 1, function(a)
		return math.tan(math.rad(a))
	end },
	asin = { 1, 1, degrees(math.asin) },
	acos = { 1, 1, degrees(math.acos) },
	atan2 = { 2, 2, function(a, b)
		return math.deg(math.atan2(a, b))
	end },
	min = { 2, MAX_ARGS, math.min },
	max = { 2, MAX_ARGS, math.max },
	clamp = { 3, 3, function(a, low, high)
		return math.max(low, math.min(high, a))
	end },
	lerp = { 3, 3, function(a, b, t)
		return a + (b - a) * t
	end },
	-- an angle brought into -180..180, for "which way round is shorter"
	wrap = { 1, 1, function(a)
		return (a + 180) % 360 - 180
	end },
}

local KEYWORDS = {
	["if"] = true, ["then"] = true, ["elseif"] = true, ["else"] = true, ["end"] = true,
	["while"] = true, ["do"] = true, ["and"] = true, ["or"] = true, ["not"] = true,
	["true"] = true, ["false"] = true,
}

local function fail(line: number, message: string)
	error(`line {line}: {message}`, 0)
end

---------------------------------------------------------------------------------------------------
-- Tokens

local function tokenize(source: string)
	local tokens = {}
	local position, line, length = 1, 1, #source

	local function add(kind: string, value: any)
		table.insert(tokens, { kind = kind, value = value, line = line })
	end

	while position <= length do
		local char = string.sub(source, position, position)
		if char == "\n" then
			line += 1
			position += 1
		elseif string.match(char, "%s") then
			position += 1
		elseif string.sub(source, position, position + 1) == "--" then
			local newline = string.find(source, "\n", position, true)
			position = newline or length + 1
		elseif string.match(char, "%d") or string.match(source, "^%.%d", position) then
			local value = string.match(source, "^%d*", position)
			value ..= string.match(source, "^%.%d+", position + #value) or ""
			value ..= string.match(source, "^[eE][%+%-]?%d+", position + #value) or ""
			local number = tonumber(value)
			if not number or string.match(source, "^[%a_]", position + #value) then
				fail(line, "badly written number")
			end
			add("number", number)
			position += #value
		elseif string.match(char, "[%a_]") then
			local word = string.match(source, "^[%a_][%w_]*", position)
			add(if KEYWORDS[word] then word else "name", word)
			position += #word
		elseif char == '"' or char == "'" then
			local close = string.find(source, char, position + 1, true)
			local newline = string.find(source, "\n", position + 1, true)
			if not close or (newline and newline < close) then
				fail(line, "text is missing its closing quote")
			end
			add("string", string.sub(source, position + 1, close - 1))
			position = close + 1
		else
			local two = string.sub(source, position, position + 1)
			if two == "==" or two == "~=" or two == "<=" or two == ">=" or two == ".." then
				add(two, two)
				position += 2
			elseif string.find("+-*/%^<>=(),", char, 1, true) then
				add(char, char)
				position += 1
			else
				fail(line, `unexpected character '{char}'`)
			end
		end
	end
	add("eof", nil)
	return tokens
end

---------------------------------------------------------------------------------------------------
-- Compiling: the source becomes a tree of closures, each taking the run state

-- binary operators: { precedence, right associative }
local BINARY = {
	["or"] = { 1 }, ["and"] = { 2 },
	["=="] = { 3 }, ["~="] = { 3 }, ["<"] = { 3 }, ["<="] = { 3 }, [">"] = { 3 }, [">="] = { 3 },
	[".."] = { 4, true },
	["+"] = { 5 }, ["-"] = { 5 },
	["*"] = { 6 }, ["/"] = { 6 }, ["%"] = { 6 },
	["^"] = { 8, true },
}
local UNARY_PRECEDENCE = 7

local function toNumber(value: any, line: number): number
	if typeof(value) ~= "number" then
		fail(line, `expected a number, got {typeof(value)}`)
	end
	return value
end

local ARITHMETIC = {
	["+"] = function(a, b)
		return a + b
	end,
	["-"] = function(a, b)
		return a - b
	end,
	["*"] = function(a, b)
		return a * b
	end,
	["/"] = function(a, b)
		return a / b
	end,
	["%"] = function(a, b)
		return a % b
	end,
	["^"] = function(a, b)
		return a ^ b
	end,
	["<"] = function(a, b)
		return a < b
	end,
	["<="] = function(a, b)
		return a <= b
	end,
	[">"] = function(a, b)
		return a > b
	end,
	[">="] = function(a, b)
		return a >= b
	end,
}

local function text(value: any): string
	if typeof(value) == "number" then
		return tostring(math.floor(value * 100 + 0.5) / 100)
	end
	return tostring(value)
end

Program.text = text

local function binary(op: string, left, right, line: number)
	if op == "and" then
		return function(state)
			return left(state) and right(state)
		end
	elseif op == "or" then
		return function(state)
			return left(state) or right(state)
		end
	elseif op == "==" then
		return function(state)
			return left(state) == right(state)
		end
	elseif op == "~=" then
		return function(state)
			return left(state) ~= right(state)
		end
	elseif op == ".." then
		return function(state)
			local joined = text(left(state)) .. text(right(state))
			return string.sub(joined, 1, Config.Computer.MaxText)
		end
	end
	local apply = ARITHMETIC[op]
	return function(state)
		local a = toNumber(left(state), line)
		local b = toNumber(right(state), line)
		return apply(a, b)
	end
end

local function parse(tokens)
	local index = 1
	local depth = 0
	local assigned: { [string]: boolean } = {}
	local reads: { { name: string, line: number } } = {}

	local function peek()
		return tokens[index]
	end
	local function take()
		local token = tokens[index]
		index += 1
		return token
	end
	local function accept(kind: string): boolean
		if peek().kind == kind then
			index += 1
			return true
		end
		return false
	end
	local function expect(kind: string)
		local token = take()
		if token.kind ~= kind then
			fail(token.line, `expected '{kind}'`)
		end
		return token
	end
	local function enter(line: number)
		depth += 1
		if depth > MAX_DEPTH then
			fail(line, "nested too deeply")
		end
	end

	local expression

	local function call(name: string, line: number)
		local math_ = MATH[name]
		local host = Program.HOST_FUNCTIONS[name]
		local limits = math_ or host
		if not limits then
			fail(line, `there is no function called '{name}'`)
		end
		expect("(")
		local args = {}
		if not accept(")") then
			repeat
				table.insert(args, expression(1))
			until not accept(",")
			expect(")")
		end
		if #args < limits[1] or #args > limits[2] then
			fail(line, `wrong number of values for '{name}'`)
		end

		if math_ then
			local fn = math_[3]
			return function(state)
				local values = {}
				for position, arg in args do
					values[position] = toNumber(arg(state), line)
				end
				return fn(table.unpack(values))
			end
		end
		return function(state)
			local values = { n = #args }
			for position, arg in args do
				values[position] = arg(state)
			end
			local ok, result = pcall(state.host.call, name, values)
			if not ok then
				fail(line, tostring(result))
			end
			return result
		end
	end

	local function primary()
		local token = take()
		local line = token.line
		if token.kind == "number" or token.kind == "string" then
			local value = token.value
			return function()
				return value
			end
		elseif token.kind == "true" or token.kind == "false" then
			local value = token.kind == "true"
			return function()
				return value
			end
		elseif token.kind == "(" then
			local inner = expression(1)
			expect(")")
			return inner
		elseif token.kind == "-" then
			local operand = expression(UNARY_PRECEDENCE)
			return function(state)
				return -toNumber(operand(state), line)
			end
		elseif token.kind == "not" then
			local operand = expression(UNARY_PRECEDENCE)
			return function(state)
				return not operand(state)
			end
		elseif token.kind == "name" then
			local name = token.value
			if peek().kind == "(" then
				return call(name, line)
			end
			if Program.INPUTS[name] then
				return function(state)
					local ok, result = pcall(state.host.read, name)
					if not ok then
						fail(line, tostring(result))
					end
					return result
				end
			elseif Program.OUTPUTS[name] then
				return function(state)
					return state.host.readOutput(name)
				end
			end
			table.insert(reads, { name = name, line = line })
			return function(state)
				local value = state.vars[name]
				if value == nil then
					return 0
				end
				return value
			end
		end
		fail(line, if token.kind == "eof" then "the program ends too early" else `unexpected '{token.value}'`)
		return nil
	end

	function expression(minimum: number)
		enter(peek().line)
		local left = primary()
		local chain = 0
		while true do
			local token = peek()
			local operator = BINARY[token.kind]
			if not operator or operator[1] < minimum then
				break
			end
			index += 1
			chain += 1
			if chain > 100 then
				fail(token.line, "expression is too long, split it up")
			end
			local right = expression(if operator[2] then operator[1] else operator[1] + 1)
			left = binary(token.kind, left, right, token.line)
		end
		depth -= 1
		return left
	end

	local block

	local function spend(state, line: number)
		state.steps += 1
		if state.steps > Config.Computer.Budget then
			fail(line, "took too long this tick (is a 'while' loop never ending?)")
		end
	end

	local function ifStatement(line: number)
		local branches = {}
		local otherwise = nil
		repeat
			local condition = expression(1)
			expect("then")
			table.insert(branches, { condition, block() })
		until not accept("elseif")
		if accept("else") then
			otherwise = block()
		end
		expect("end")
		return function(state)
			spend(state, line)
			for _, branch in branches do
				if branch[1](state) then
					branch[2](state)
					return
				end
			end
			if otherwise then
				otherwise(state)
			end
		end
	end

	local function statement()
		local token = take()
		local line = token.line
		if token.kind == "if" then
			return ifStatement(line)
		elseif token.kind == "while" then
			local condition = expression(1)
			expect("do")
			local body = block()
			expect("end")
			return function(state)
				spend(state, line)
				while condition(state) do
					spend(state, line)
					body(state)
				end
			end
		elseif token.kind == "name" then
			local name = token.value
			if peek().kind == "(" then
				local run = call(name, line)
				return function(state)
					spend(state, line)
					run(state)
				end
			end
			expect("=")
			local value = expression(1)
			if Program.INPUTS[name] then
				fail(line, `'{name}' is a reading, it can't be set`)
			elseif MATH[name] or Program.HOST_FUNCTIONS[name] then
				fail(line, `'{name}' is a function, pick another name`)
			elseif Program.OUTPUTS[name] then
				return function(state)
					spend(state, line)
					local result = value(state)
					if typeof(result) ~= "number" and typeof(result) ~= "boolean" then
						fail(line, `'{name}' needs a number`)
					end
					state.host.write(name, result)
				end
			end
			assigned[name] = true
			return function(state)
				spend(state, line)
				state.vars[name] = value(state)
			end
		end
		fail(line, if token.kind == "eof" then "the program ends too early" else `unexpected '{token.value}'`)
		return nil
	end

	function block()
		enter(peek().line)
		local statements = {}
		while true do
			local kind = peek().kind
			if kind == "eof" or kind == "end" or kind == "else" or kind == "elseif" then
				break
			end
			table.insert(statements, statement())
		end
		depth -= 1
		return function(state)
			for _, run in statements do
				run(state)
			end
		end
	end

	local body = block()
	if peek().kind ~= "eof" then
		fail(peek().line, `'{peek().value}' has nothing to close`)
	end
	for _, read in reads do
		if not assigned[read.name] then
			fail(read.line, `unknown name '{read.name}'`)
		end
	end
	return body
end

function Program.compile(source: string)
	if typeof(source) ~= "string" then
		return nil, "no program"
	end
	if #source > Config.Computer.MaxSource then
		return nil, `the program is longer than {Config.Computer.MaxSource} characters`
	end
	local ok, result = pcall(function()
		return parse(tokenize(source))
	end)
	if not ok then
		return nil, tostring(result)
	end
	return setmetatable({ body = result }, Program)
end

function Program:run(host, vars: { [string]: any }): (boolean, string?)
	local state = { host = host, vars = vars, steps = 0 }
	local ok, message = pcall(self.body, state)
	if not ok then
		return false, tostring(message)
	end
	return true
end

return Program
