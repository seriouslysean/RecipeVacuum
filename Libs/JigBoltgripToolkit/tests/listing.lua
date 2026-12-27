-- Reads a file through the Lua 5.1 compiler's listing (`luac -l -l`), for conformance's client check and
-- tools/client-api.lua. Each call, presence test and global set is resolved from the instructions that feed it, so a
-- local named like a global is never taken for it.
--   local listing = dofile("tests/listing.lua")
--   local luac = listing.Compiler(arg[-1])          -- the compiler beside the running Lua, checked to be 5.1
--   local found = listing.Read(luac, path)          -- { calls = { { name, line } }, tests, sets, defines }
-- tests, sets and defines are sets of names: tested for presence, set as a global, set as a global to a function.
-- A name is a global (GetTime) or a field of a global read with a constant key (C_Item.GetItemCount, string.format).
-- A name is given only when its origin is certain; anything else is left unresolved and unseen. A register's origin is
-- certain when the last instruction before the use that wrote it reaches the use on every path: every jump that lands
-- between them leaves from between them, so no other path enters (a loop's back edge or another branch does). An
-- upvalue's origin is certain when its local is written once, at its declaration, and no function sets it (SETUPVAL).
-- Not resolved either: `_G.Name()`, `rawget`, a key that is not a constant, and code in strings (secure snippets, macros).
local listing = {}

-- Runs a command and returns its output and exit status: Lua 5.1's popen gives no status of its own.
local function Run(command)
	local pipe = assert(io.popen(command .. " 2>&1; echo \"exit=$?\""))
	local output = pipe:read("*a")
	pipe:close()
	local text, status = output:match("^(.-)exit=(%d+)%s*$")
	return text or output, tonumber(status)
end

-- The compiler beside the interpreter (luac beside lua, luac5.1 beside lua5.1), refused unless it is Lua 5.1's: another
-- version's listing has other instructions.
function listing.Compiler(interpreter)
	local luac = (interpreter or "lua"):gsub("lua([%d.]*)$", "luac%1")
	local version, status = Run(("%q -v"):format(luac))
	assert(status == 0 and version:find("^Lua 5%.1"),
		("%s is not Lua 5.1's compiler (%s); run the checks on PUC Lua 5.1 with its luac beside it (tools/setup-lua.sh)")
			:format(luac, version:gsub("%s+$", "")))
	return luac
end

-- Instructions that write register A alone; the rest are below.
local WRITES_A = { MOVE = true, LOADK = true, LOADBOOL = true, GETUPVAL = true, GETGLOBAL = true, GETTABLE = true,
	NEWTABLE = true, ADD = true, SUB = true, MUL = true, DIV = true, MOD = true, POW = true, UNM = true, NOT = true,
	LEN = true, CONCAT = true, TESTSET = true, CLOSURE = true, FORPREP = true }
-- A count of 0 means "up to the top of the stack" (lopcodes.h). luac prints only the operands an instruction uses, so
-- TFORLOOP's C is printed second.
local function Writes(op, a, b, c, register)
	if WRITES_A[op] then return register == a end
	if op == "LOADNIL" then return register >= a and register <= b end
	if op == "SELF" then return register == a or register == a + 1 end
	if op == "CALL" then return register >= a and (c == 0 or register <= a + c - 2) end
	if op == "VARARG" then return register >= a and (b == 0 or register <= a + b - 2) end
	if op == "FORLOOP" then return register >= a and register <= a + 3 end
	if op == "TFORLOOP" then return register >= a + 3 and register <= a + 2 + b end
	return false
end

function listing.Read(luac, path)
	-- The client reads a file that opens with a UTF-8 byte order mark, as many of Blizzard's do; luac 5.1 does not.
	local handle = assert(io.open(path, "rb"))
	local source = handle:read("*a")
	handle:close()
	local listed = path
	if source:sub(1, 3) == "\239\187\191" then
		listed = os.tmpname()
		local copy = assert(io.open(listed, "wb"))
		copy:write(source:sub(4))
		copy:close()
	end
	local text, status = Run(("%q -p -l -l %q"):format(luac, listed))
	if listed ~= path then os.remove(listed) end
	assert(status == 0 and text:find("^%s*main <"), ("%s could not list %s: %s"):format(luac, path, text:sub(1, 300)))
	-- Functions in listing order, each with its instructions, constants and the address its CLOSURE names.
	local functions, current, section = {}, nil, nil
	for line in text:gmatch("[^\n]+") do
		local address = (line:find("^main <") or line:find("^function <")) and line:match(" bytes at (0x%x+)%)$")
		if line:find("^main <") or line:find("^function <") then
			current = { code = {}, constants = {}, upvalues = 0, address = address }
			functions[#functions + 1], section = current, "code"
		elseif line:find("^%d+%+? params?,") then
			current.upvalues = tonumber(line:match("(%d+) upvalues?"))
		elseif line:find("^constants %(") then
			section = "constants"
		elseif line:find("^locals %(") then
			section, current.locals = "locals", {}
		elseif line:find("^upvalues %(") then
			section = nil
		elseif section == "locals" then
			-- luac prints a local's first and last pc one past, so in the listing's own numbering it is live in [start, stop).
			local start, stop = line:match("^%s+%d+%s+.-%s+(%d+)%s+(%d+)%s*$")
			if start then current.locals[#current.locals + 1] = { start = tonumber(start), stop = tonumber(stop) } end
		elseif section == "code" then
			local at, op, operands, comment = line:match("^%s+%d+%s+%[(%d+)%]%s+(%u+)%s+([%-%d ]+)(.*)$")
			if op then
				local a, b, c = operands:match("^(%-?%d+)%s*(%-?%d*)%s*(%-?%d*)")
				current.code[#current.code + 1] = { line = tonumber(at), op = op, a = tonumber(a), b = tonumber(b),
					c = tonumber(c), closure = comment:match("; (0x%x+)"), to = tonumber(comment:match("; to (%d+)")) }
			end
		elseif section == "constants" then
			local index, value = line:match("^%s+(%d+)%s+(.*)$")
			if index then current.constants[tonumber(index)] = value:match('^"(.*)"$') or false end
		end
	end
	local byAddress = {}
	for _, fn in ipairs(functions) do byAddress[fn.address or ""] = fn end

	-- A CLOSURE is followed by one pseudo-instruction per upvalue it binds: MOVE names the parent's register, GETUPVAL the
	-- parent's own upvalue. They write nothing in the parent; they tell the child where each upvalue came from.
	for _, fn in ipairs(functions) do
		fn.skip = {}
		for pc, instruction in ipairs(fn.code) do
			local child = instruction.op == "CLOSURE" and byAddress[instruction.closure or ""]
			for offset = 1, child and child.upvalues or 0 do
				local binding = fn.code[pc + offset]
				fn.skip[pc + offset] = true
				child.bound = child.bound or {}
				child.bound[offset - 1] = binding and { fn = fn, pc = pc, op = binding.op, from = binding.b }
			end
		end
	end
	-- Where each jump lands, and from where: a jump, a for loop's two jumps, and the instructions that skip the next one.
	local SKIPS = { EQ = true, LT = true, LE = true, TEST = true, TESTSET = true, TFORLOOP = true }
	for _, fn in ipairs(functions) do
		fn.from = {}
		for pc, instruction in ipairs(fn.code) do
			local target = instruction.to
			if not fn.skip[pc] and (SKIPS[instruction.op] or (instruction.op == "LOADBOOL" and instruction.c ~= 0)) then target = pc + 2 end
			if target and not fn.skip[pc] then
				fn.from[target], fn.jumps = fn.from[target] or {}, true
				table.insert(fn.from[target], pc)
			end
		end
	end
	-- The instruction before pc that wrote the register, or nil. A data table's constructor is one function of thousands of
	-- instructions that name one register, so each search stops where the last one for that register began.
	local function Writer(fn, pc, register)
		fn.searched = fn.searched or {}
		local last = fn.searched[register]
		if last and last.pc > pc then last = nil end
		local writer = last and last.writer
		for back = pc - 1, last and last.pc or 1, -1 do
			local instruction = fn.code[back]
			if not fn.skip[back] and Writes(instruction.op, instruction.a, instruction.b, instruction.c, register) then
				writer = back
				break
			end
		end
		fn.searched[register] = { pc = pc, writer = writer }
		return writer
	end
	-- True when every path to pc passes through the writer at pc `writer`: each jump landing in (writer, pc] leaves from
	-- within [writer, pc).
	local function Certain(fn, writer, pc)
		for target = writer + 1, fn.jumps and pc or writer do
			for _, origin in ipairs(fn.from[target] or {}) do
				if origin < writer or origin >= pc then return false end
			end
		end
		return true
	end
	-- The local an upvalue names, as its function, register and live range, following upvalues of upvalues.
	local function Root(fn, index, depth)
		local binding = fn.bound and fn.bound[index]
		if not binding or depth >= 16 then return nil end
		if binding.op == "GETUPVAL" then return Root(binding.fn, binding.from, depth + 1) end
		if binding.op ~= "MOVE" then return nil end
		-- Locals live at a pc hold registers 0, 1, 2... in declaration order; a local function's own local starts just
		-- after its CLOSURE.
		local live = 0
		for _, entry in ipairs(binding.fn.locals or {}) do
			if entry.start <= binding.pc + 1 and binding.pc < entry.stop then
				if live == binding.from then return binding.fn, binding.from, entry end
				live = live + 1
			end
		end
	end
	local written = {}
	for _, fn in ipairs(functions) do
		for pc, instruction in ipairs(fn.code) do
			if instruction.op == "SETUPVAL" and not fn.skip[pc] then
				local _, _, entry = Root(fn, instruction.b, 0)
				if entry then written[entry] = true end
			end
		end
	end
	local function Constant(fn, operand) return operand and operand < 0 and fn.constants[-operand] or nil end
	-- What a register holds at pc when its origin is certain: a global's name, a field of a global read with a constant
	-- key, or for LOADK its string.
	local Resolve
	local function Upvalue(fn, index, depth)
		local owner, register, entry = Root(fn, index, depth)
		if not owner or written[entry] then return nil end
		for pc = entry.start, entry.stop - 1 do
			local instruction = owner.code[pc]
			if instruction and not owner.skip[pc]
				and Writes(instruction.op, instruction.a, instruction.b, instruction.c, register) then return nil end
		end
		return Resolve(owner, entry.start, register, depth + 1)
	end
	function Resolve(fn, pc, register, depth)
		if depth >= 16 then return nil end
		local back = Writer(fn, pc, register)
		if not back or not Certain(fn, back, pc) then return nil end
		local instruction = fn.code[back]
		if instruction.op == "GETGLOBAL" then return Constant(fn, instruction.b) or nil, "global" end
		if instruction.op == "LOADK" then return Constant(fn, instruction.b) or nil, "string" end
		if instruction.op == "MOVE" then return Resolve(fn, back, instruction.b, depth + 1) end
		if instruction.op == "GETUPVAL" then return Upvalue(fn, instruction.b, depth + 1) end
		if instruction.op == "GETTABLE" then
			local key = Constant(fn, instruction.c)
			local owner, kind = Resolve(fn, back, instruction.b, depth + 1)
			if key and owner and kind == "global" and not owner:find(".", 1, true) then return owner .. "." .. key, "global" end
		end
	end

	local found = { calls = {}, tests = {}, sets = {}, defines = {} }
	for _, fn in ipairs(functions) do
		local skip = fn.skip
		local function Function(pc, register)
			local back = Writer(fn, pc, register)
			return back and fn.code[back].op == "CLOSURE"
		end
		local function Set(pc, name, value)
			found.sets[name] = true
			if Function(pc, value) then found.defines[name] = true end
		end
		local function Name(pc, operand)
			if not operand or operand < 0 then return nil end
			local name, kind = Resolve(fn, pc, operand, 0)
			return kind == "global" and name or nil
		end
		for pc, instruction in ipairs(fn.code) do
			local op = instruction.op
			if skip[pc] then
				op = "binding" -- an upvalue the CLOSURE before binds, not an instruction
			end
			if op == "CALL" or op == "TAILCALL" then
				local name = Name(pc, instruction.a)
				if name then found.calls[#found.calls + 1] = { name = name, line = instruction.line } end
			elseif op == "TEST" then
				local name = Name(pc, instruction.a)
				if name then found.tests[name] = true end
			elseif op == "TESTSET" or op == "NOT" then
				local name = Name(pc, instruction.b)
				if name then found.tests[name] = true end
			elseif op == "EQ" then
				for _, operand in ipairs({ instruction.b, instruction.c }) do
					local name = Name(pc, operand)
					if name then found.tests[name] = true end
				end
			elseif op == "SETGLOBAL" then
				local name = Constant(fn, instruction.b)
				if name then Set(pc, name, instruction.a) end
			elseif op == "SETTABLE" then
				-- _G.Name = and _G[key] = with a constant or a local holding a constant string; and C_X.Name =.
				local owner = Name(pc, instruction.a)
				local key = Constant(fn, instruction.b)
				if not key and instruction.b >= 0 then
					local value, kind = Resolve(fn, pc, instruction.b, 0)
					key = kind == "string" and value or nil
				end
				if owner == "_G" and key then Set(pc, key, instruction.c) end
				if owner and owner ~= "_G" and key and not owner:find(".", 1, true) then Set(pc, owner .. "." .. key, instruction.c) end
			end
		end
	end
	return found
end

return listing
