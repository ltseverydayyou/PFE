-- NA runs this only if Telemetry Consent option is enabled.
-- Logs account/game IDs, platform, executor, Roblox version, viewport and input type.
-- Helps us fix bugs, especially UI issues on different devices.
-- Reports go through Cloudflare to Discord. The webhook token stays on the server.
-- Error reports have their own opt-in setting.

local PROXY = "https://discord-relay.ltseverydayyou.workers.dev" -- quit missinforming payloads mf your vibecoding techniques are SHIT  |  https://bigrat.monster <- pastebin rat allegations?1?!?!!?! 😱

local blacklistMessage = "are you serious???" -- your very much favorite word ahhhhhhhhhhh
local ctx = ...
if type(ctx) ~= "table" or type(ctx.service) ~= "function" or type(ctx.work) ~= "table" then
	return false, "NA context required"
end
if ctx.telemetryConsent ~= true then
	return false, "Telemetry consent required"
end
if type(ctx.isBlacklisted) ~= "function" then
	return false, "NA blacklist context required"
end
local function blocked(uid)
	local ok, value = pcall(ctx.isBlacklisted, uid)
	return ok and value == true
end

local function index(obj, key)
	return obj[key]
end

local function assign(obj, key, value)
	obj[key] = value
end

local NAlib = {}

NAlib.isProperty = function(inst, prop)
	local ok, result = pcall(index, inst, prop)
	if not ok then
		return nil
	end
	return result
end

NAlib.setProperty = function(inst, prop, value)
	local ok = pcall(assign, inst, prop, value)
	return ok
end

local function getProperty(inst, prop, fallback)
	local value = NAlib.isProperty(inst, prop)
	if value == nil then
		return fallback
	end
	return value
end

local __lt = ctx.resolver
local services = {}

local function Service(name)
	if services[name] then
		return services[name]
	end
	local ok, svc = pcall(ctx.service, name)
	if not ok then svc = nil end
	if not svc and type(__lt) == "table" then
		if type(cloneref) == "function" and type(__lt.cs) == "function" then
			local ok, value = pcall(__lt.cs, name, cloneref)
			if ok then svc = value end
		end
		if not svc and type(__lt.gs) == "function" then
			local ok, value = pcall(__lt.gs, name)
			if ok then svc = value end
		end
	end
	if not svc then
		local ok, value = pcall(function()
			if type(cloneref) == "function" then
				return cloneref(game:GetService(name))
			end
			return game:GetService(name)
		end)
		if ok then svc = value end
	end
	services[name] = svc
	return svc
end

local owner = ctx.work
local runKey = "__NASecurityWork"
local prior = rawget(owner, runKey)
if type(prior) == "table" and type(prior.cancel) == "function" then
	pcall(prior.cancel)
end
local state = { jobs = {}; started = os.clock(); phase = "checking"; cancelled = false; }
rawset(owner, runKey, state)

local function alive()
	if state.cancelled then return false end
	if rawget(owner, runKey) ~= state then return false end
	if type(ctx.isActive) == "function" then
		local ok, active = pcall(ctx.isActive)
		return ok and active == true
	end
	return true
end

local function cancelJob(job)
	if not job then return end
	job.active = false
	state.jobs[job] = nil
	local th = job.thread
	job.thread = nil
	if th and th ~= coroutine.running() and coroutine.status(th) ~= "dead" then
		pcall(task.cancel, th)
	end
end

state.cancel = function()
	state.cancelled = true
	for job in pairs(state.jobs) do cancelJob(job) end
end

local function startJob(fn)
	local job = { active = true; }
	state.jobs[job] = true
	job.thread = task.defer(function()
		local ok, value = pcall(fn)
		if job.active and alive() then
			job.ok = ok
			job.value = value
			job.done = true
			job.at = os.clock()
		end
		state.jobs[job] = nil
		job.thread = nil
		if state.done and next(state.jobs) == nil then state.cancel = nil end
	end)
	return job
end

local function awaitJob(job, deadline)
	while not job.done and alive() and os.clock() < deadline do task.wait(0.03) end
	if not job.done or not alive() or (job.at or math.huge) > deadline then
		cancelJob(job)
		return false, alive() and "timeout" or "cancelled"
	end
	local ok, value = job.ok, job.value
	job.ok = nil
	job.value = nil
	job.active = false
	return ok, value
end

local function limited(seconds, fn)
	local deadline = os.clock() + math.max(0.05, seconds)
	return awaitJob(startJob(fn), deadline)
end

-- In case anti-kick blocks the kick. This loop can freeze the client.
local function stop(msg)
	state.phase = "rejected"
	state.cancel()
	local players = Service("Players")
	local lp = players and players.LocalPlayer
	if lp then pcall(function() lp:Kick(msg or blacklistMessage) end) end
	task.wait(1)
	repeat
	until false
end

local function addId(t, id)
	id = tonumber(id)
	if id and id > 0 then
		t[id] = true
	end
end

local function addText(t, value)
	value = type(value) == "string" and value or tostring(value or "")
	if value ~= "" then
		t[value:lower()] = true
	end
end

local function sameText(a, b)
	if type(a) ~= "string" or type(b) ~= "string" then
		return false
	end
	return a:lower() == b:lower()
end

local function markSpoof(out, why)
	out.spoof = true
	out.reasons[#out.reasons + 1] = why
end

local reqFns = { request, http_request, (syn and syn.request), (http and http.request) }
local http
for i = 1, 4 do
	local fn = reqFns[i]
	if type(fn) == "function" then http = fn; break end
end
local HttpService = Service("HttpService")

local executor, execVer = "Unknown", "Unknown"
local resolver = identifyexecutor or identifyexec
if type(resolver) == "function" then
	local ok, name, ver = pcall(resolver)
	if ok then
		if name ~= nil and tostring(name) ~= "" then executor = tostring(name) end
		if ver ~= nil and tostring(ver) ~= "" then execVer = tostring(ver) end
	end
end
local nativeFn = getProperty(HttpService, "RequestAsync", nil)
local native = type(http) ~= "function" and type(nativeFn) == "function"
state.transport = native and "roblox" or "executor"

local function post(opts)
	if native then
		local ok, resp = pcall(function()
			return HttpService:RequestAsync({
				Url = opts.Url; Method = opts.Method; Headers = opts.Headers; Body = opts.Body;
			})
		end)
		if ok then return resp end
		local msg = tostring(resp):lower()
		local blocked = msg:find("http requests are not enabled", 1, true)
			or msg:find("http requests can only be executed by game server", 1, true)
			or msg:find("current identity", 1, true)
			or msg:find("lacking capability", 1, true)
		if not blocked then error(resp, 0) end
		native = false
		state.transport = "executor"
	end
	if type(http) == "function" then return http(opts) end
end

local function jdec(str)
	if type(str) ~= "string" or str == "" then
		return nil
	end
	local ok, res = pcall(function()
		return HttpService:JSONDecode(str)
	end)
	if ok then
		return res
	end
end

local function jenc(tab)
	local ok, res = pcall(function()
		return HttpService:JSONEncode(tab)
	end)
	if ok then
		return res
	end
end

local function status(resp)
	if type(resp) ~= "table" then return nil end
	return tonumber(resp.StatusCode or resp.statusCode or resp.status or resp.Status)
end

local function response(resp)
	if type(resp) == "string" then return #resp <= 262144 and resp or nil end
	if type(resp) ~= "table" then return nil end
	local body = resp.Body or resp.body
	return type(body) == "string" and #body <= 262144 and body or nil
end

local function reqBody(url, method, body)
	method = method or "GET"
	local ok, resp = limited(3, function()
		if method == "GET" then return game:HttpGet(url) end
		if type(http) ~= "function" then return nil end
		return http({
			Url = url;
			Method = method;
			Headers = { Accept = "application/json"; ["Content-Type"] = "application/json"; };
			Body = body;
			Timeout = 3;
		})
	end)
	if not ok then return nil end
	local code = status(resp)
	if code and (code < 200 or code >= 300) then return nil end
	return response(resp)
end

local userRows = {}
local function userInfo(uid)
	uid = tonumber(uid)
	if not uid or uid <= 0 then return nil end
	if userRows[uid] ~= nil then return userRows[uid] or nil end
	userRows[uid] = false
	local users = Service("UserService")
	if not users then return nil end
	local ok, rows = limited(3, function()
		return users:GetUserInfosByUserIdsAsync({ uid })
	end)
	if ok and type(rows) == "table" then
		for _, row in pairs(rows) do
			if type(row) == "table" and tonumber(row.Id) == uid and type(row.Username) == "string" and row.Username ~= "" then
				userRows[uid] = row
				return row
			end
		end
	end
	return nil
end

local function apiIdFromName(name, known)
	if type(name) ~= "string" or name == "" then
		return nil
	end

	local info = userInfo(known)
	if info and sameText(info.Username, name) then
		return tonumber(info.Id), info.Username, info.DisplayName
	end

	local body = jenc({
		usernames = { name },
		excludeBannedUsers = false
	})
	if type(body) ~= "string" then
		return nil
	end

	local data = jdec(reqBody("https://users.roblox.com/v1/usernames/users", "POST", body))
	local row = type(data) == "table" and type(data.data) == "table" and data.data[1] or nil
	if type(row) ~= "table" then
		return nil
	end

	local id = tonumber(row.id)
	local real = type(row.name) == "string" and row.name or ""
	if id and id > 0 and real ~= "" then
		return id, real, type(row.displayName) == "string" and row.displayName or nil
	end
end

local function apiNameFromId(uid)
	uid = tonumber(uid)
	if not uid or uid <= 0 then
		return nil
	end

	local row = userInfo(uid)
	if row then return row.Username, row.DisplayName end

	local data = jdec(reqBody("https://users.roblox.com/v1/users/" .. tostring(uid), "GET"))
	if type(data) ~= "table" then
		return nil
	end

	local id = tonumber(data.id)
	local real = type(data.name) == "string" and data.name or ""
	if id and id == uid and real ~= "" then
		return real, type(data.displayName) == "string" and data.displayName or nil
	end
end

-- Check the real ID from the username to catch blacklist bypass attempts.
local function getNameId(players, name)
	if not players or type(name) ~= "string" or name == "" then
		return nil
	end
	local ok, got = limited(3, function()
		return players:GetUserIdFromNameAsync(name)
	end)
	got = ok and tonumber(got) or nil
	if got and got > 0 then
		return got
	end
end

-- Check the real username from the ID to catch spoofed identities.
local function getIdName(players, uid)
	uid = tonumber(uid)
	if not players or not uid or uid <= 0 then
		return nil
	end
	local ok, got = limited(3, function()
		return players:GetNameFromUserIdAsync(uid)
	end)
	if ok and type(got) == "string" and got ~= "" then
		return got
	end
end

local function keyList(tab)
	local out = {}
	for key in pairs(tab) do
		out[#out + 1] = key
	end
	table.sort(out, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return out
end

local identity
-- Compare both lookups with LocalPlayer to catch spoofed IDs or names.
local function getIdentity()
	if identity then return identity end
	local out = {
		ids = {},
		names = {},
		reasons = {},
		spoof = false,
	}
	local players = Service("Players")
	local lp = players and players.LocalPlayer
	if not lp then
		markSpoof(out, "missing_local_player")
		return out
	end

	local uid = getProperty(lp, "UserId", nil)

	uid = tonumber(uid)
	local name = tostring(getProperty(lp, "Name", ""))
	local dname = tostring(getProperty(lp, "DisplayName", ""))

	out.uid = uid
	out.name = name
	out.displayName = dname
	addId(out.ids, uid)
	addText(out.names, name)
	addText(out.names, dname)

	if not uid or uid < 2 then
		markSpoof(out, "invalid_user_id")
	end

	if name == "" then
		markSpoof(out, "missing_username")
	end

	if name ~= "" then
		local mid = getNameId(players, name)
		if mid then
			out.nameId = mid
			addId(out.ids, mid)
			if uid and uid >= 2 and uid ~= mid then
				markSpoof(out, "name_to_id_mismatch")
			end
		end

		local aid, aname, adname = apiIdFromName(name, mid or uid)
		if aid then
			out.apiNameId = aid
			out.apiName = aname
			out.apiDisplayName = adname
			addId(out.ids, aid)
			addText(out.names, aname)
			addText(out.names, adname)
			if uid and uid >= 2 and uid ~= aid then
				markSpoof(out, "api_name_to_id_mismatch")
			end
			if mid and mid ~= aid then
				markSpoof(out, "async_api_id_mismatch")
			end
			if aname ~= "" and not sameText(name, aname) then
				markSpoof(out, "api_username_mismatch")
			end
		end
	end

	if uid and uid > 0 then
		local real = getIdName(players, uid)
		if real then
			out.idName = real
			addText(out.names, real)
			if name ~= "" and not sameText(name, real) then
				markSpoof(out, "id_to_name_mismatch")
			end
		end

		local apiName, apiDname = apiNameFromId(uid)
		if apiName then
			out.apiIdName = apiName
			out.apiIdDisplayName = apiDname
			addText(out.names, apiName)
			addText(out.names, apiDname)
			if name ~= "" and not sameText(name, apiName) then
				markSpoof(out, "api_id_to_name_mismatch")
			end
			if real and not sameText(real, apiName) then
				markSpoof(out, "async_api_name_mismatch")
			end
		end
	end

	out.bestId = out.apiNameId or out.nameId or (uid and uid >= 2 and uid or nil)
	out.idList = keyList(out.ids)
	out.nameList = keyList(out.names)
	identity = out
	return out
end

local function isBlacklisted()
	local id = getIdentity()
	for uid in pairs(id.ids) do
		if blocked(uid) then
			return true, id
		end
	end
	if id.spoof == true then
		return true, id
	end
	return false, id
end

local players = Service("Players")
local lp = players and players.LocalPlayer
local localId = getProperty(lp, "UserId", nil)
localId = tonumber(localId)
local localName = tostring(getProperty(lp, "Name", ""))
if not lp or not localId or localId < 2 or localId % 1 ~= 0 or localName == "" or blocked(localId) then
	stop(blacklistMessage)
end
local bad = isBlacklisted()
if not alive() then state.cancel(); error("NA diagnostics were cancelled.", 0) end
if bad then stop(blacklistMessage) end

local function ServiceCall(name, method, ...)
	if type(__lt) == "table" and type(__lt.cm) == "function" then
		local ok, result = pcall(__lt.cm, name, method, ...)
		if ok then
			return result
		end
	end

	local svc = Service(name)
	if svc == nil then
		return nil
	end

	local okMethod, member = pcall(function()
		return svc[method]
	end)
	if not okMethod or type(member) ~= "function" then
		return nil
	end

	local okCall, result = pcall(member, svc, ...)
	if okCall then
		return result
	end

	return nil
end

state.phase = "ready"

-- Only send logs while telemetry is enabled.
local function logRun()
	if not alive() or ctx.telemetryConsent ~= true then return end
	state.phase = "logging"
	local started = os.clock()
	local uid = tonumber(identity.bestId or identity.uid)
	local pid = tonumber(getProperty(game, "PlaceId", 0))
	local gid = tonumber(getProperty(game, "GameId", 0))
	if not uid or uid < 1 or uid % 1 ~= 0 or not pid or pid < 1 or pid % 1 ~= 0 or not gid or gid < 1 or gid % 1 ~= 0 then
		state.phase = "invalid_event"
		return
	end
	local function safeLabel(value, limit)
		value = tostring(value):gsub("[^%w ._+()%-]", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, limit)
		if not value:match("^%w") then return "Unknown" end
		return value
	end
	local exec = safeLabel(executor, 48)
	local ver = safeLabel(execVer, 32)
	local plat = ServiceCall("UserInputService", "GetPlatform")
	plat = plat and tostring(getProperty(plat, "Name", plat)):lower() or ""
	if plat == "macos" then plat = "osx" end
	local plats = {windows = true; android = true; ios = true; osx = true; linux = true; mobile = true; desktop = true;}
	if not plats[plat] then
		plat = getProperty(Service("UserInputService"), "TouchEnabled", false) and "mobile" or "desktop"
	end
	local width, height = 0, 0
	pcall(function()
		local cam = workspace.CurrentCamera
		if cam then
			width = math.clamp(math.floor(cam.ViewportSize.X), 0, 16384)
			height = math.clamp(math.floor(cam.ViewportSize.Y), 0, 16384)
		end
	end)
	local okVer, rbVer = pcall(version)
	rbVer = okVer and tostring(rbVer) or "unknown"
	if #rbVer > 32 or not rbVer:match("^%d[%d%.]*$") then rbVer = "unknown" end
	local uis = Service("UserInputService")
	local mask = 0
	for i, prop in {"TouchEnabled", "KeyboardEnabled", "MouseEnabled", "GamepadEnabled"} do
		if getProperty(uis, prop, false) == true then mask += 2^(i - 1) end
	end
	local payload = jenc({
		event = "na_execution";
		consent = true;
		userId = uid;
		placeId = pid;
		universeId = gid;
		executor = exec;
		executorVersion = ver;
		platform = plat;
		variant = ctx.testing == true and "testing" or "normal";
		robloxVersion = rbVer;
		viewportWidth = width;
		viewportHeight = height;
		inputMask = mask;
		detailsMs = math.clamp(math.floor((os.clock() - started) * 1000), 0, 60000);
	})
	if not payload then state.phase = "encode_failed"; return end
	if not alive() or ctx.telemetryConsent ~= true then return end
	local ok, resp = limited(8, function()
		return post({
			Url = PROXY.."/v2/telemetry";
			Method = "POST";
			Timeout = 8;
			Headers = { ["Content-Type"] = "application/json"; ["User-Agent"] = "WEAO-3PService"; }; -- sexy user-agent right????? right???????????                                                                                           god kill me
			Body = payload;
		})
	end)
	if not alive() then return end
	local code = ok and status(resp)
	if code == 202 then
		state.phase = "acknowledged"
	else
		state.phase = "delivery_failed"
	end
end

startJob(function()
	task.wait(0.15)
	local ok = pcall(logRun)
	if not ok and alive() then state.phase = "logging_failed" end
	state.done = true
end)
return true