-- EGM core: route recorder for the guild bank bot (needs SuperWoW: UnitPosition, ExportFile). The bot has no map data,
-- so it runs only paths a player really ran: /egm route start <name>, run the way (on the floor, around things), then
-- /egm route stop. The points go to imports/egm_route_<name>.txt: "EGM-ROUTE 1", then "P x y z t" (world position as
-- UnitPosition gives it, seconds since the start), at most every 0.2 s and only when moved. Copy that file to the bot.
EGM = EGM or {}
local R = {}
EGM.Route = R

R.EVERY = 0.2       -- seconds between two samples
R.MOVED = 0.3       -- yards moved before a new point is kept
R.MAX = 3000        -- points (10 minutes of running)

local rec = nil     -- { name, pts, t, clock, x, y, z }

local function say(s) EGM.Util.print("|cff66ccffRoute:|r " .. s) end
local function here()
  if not UnitPosition then return nil end
  local ok, x, y, z = pcall(UnitPosition, "player")
  if not ok or not tonumber(x) or not tonumber(y) then return nil end
  return tonumber(x), tonumber(y), tonumber(z) or 0
end
local function keep(force)
  local x, y, z = here()
  if not x then return end
  local last = rec.pts[table.getn(rec.pts)]
  if not force and last then
    local dx, dy, dz = x - last[1], y - last[2], z - last[3]
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d < R.MOVED then return end
  end
  if table.getn(rec.pts) >= R.MAX then return end
  table.insert(rec.pts, { x, y, z, rec.clock })
end

function R.recording() return rec ~= nil end

function R.start(name)
  if not (UnitPosition and ExportFile) then return say("needs SuperWoW (UnitPosition and ExportFile): not found.") end
  name = string.gsub(name or "", "[^%w_%-]", "")
  if name == "" then return say("give the route a name: /egm route start mailbox-banker") end
  if not here() then return say("UnitPosition gives no position here.") end
  rec = { name = name, pts = {}, clock = 0, t = 0 }
  keep(true)
  say("recording '" .. name .. "'. Run the way as a player would, then /egm route stop.")
end

function R.stop()
  if not rec then return say("not recording.") end
  keep(true)
  local out, len = { "EGM-ROUTE 1" }, 0
  for i = 1, table.getn(rec.pts) do
    local p = rec.pts[i]
    table.insert(out, string.format("P %.3f %.3f %.3f %.2f", p[1], p[2], p[3], p[4]))
    if i > 1 then
      local q = rec.pts[i - 1]
      local dx, dy, dz = p[1] - q[1], p[2] - q[2], p[3] - q[3]
      len = len + math.sqrt(dx * dx + dy * dy + dz * dz)
    end
  end
  local file = "egm_route_" .. rec.name
  local ok = pcall(ExportFile, file, table.concat(out, "\n"))
  if ok then
    say(string.format("'%s' saved: %d points, %.1f yards, %.1f s -> imports\\%s.txt", rec.name, table.getn(rec.pts), len, rec.clock, file))
  else
    say("could not write the file.")
  end
  rec = nil
end

function R.tick(dt)
  if not rec then return end
  rec.clock = rec.clock + (dt or 0)
  rec.t = rec.t + (dt or 0)
  if rec.t < R.EVERY then return end
  rec.t = 0
  keep(false)
end

function R.slash(rest)
  local _, _, cmd, arg = string.find(rest or "", "^(%S*)%s*(.-)%s*$")
  if cmd == "start" then R.start(arg)
  elseif cmd == "stop" then R.stop()
  else
    local x, y, z = here()
    say(x and string.format("you are at %.1f %.1f %.1f. /egm route start <name>, run, /egm route stop", x, y, z)
      or "needs SuperWoW. /egm route start <name>, run, /egm route stop")
  end
end

if CreateFrame then
  local f = CreateFrame("Frame", "EGMRouteFrame")
  f:SetScript("OnUpdate", function() if rec then R.tick(arg1) end end)
end
