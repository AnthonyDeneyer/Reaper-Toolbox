-- @description Rename subproject pieces after the item they cover
-- @author Anthony Deneyer
-- @version 1.1
-- @changelog
--   Uses the name of the item's original (first) take, not the active one: RX "Edit in RX" and
--   apply FX create "xxx copy 001" / "xxx render 001" takes that must not end up in the names.
-- @about
--   For each piece of a subproject (item whose source is a .rpp), looks at the part of the
--   subproject it plays and renames the piece's take like the original (first) take of the
--   item found there (the item with the largest overlap).
--   Works on the selected items, or on every subproject item of the project when nothing is selected.
--   The subproject is read from its open tab if it is open, otherwise from its .rpp file.

local r = reaper

-- ---------------------------------------------------------------- helpers

local function norm(p) return (p or ""):gsub("\\", "/"):lower() end

-- first token of a .rpp value: "quoted", 'quoted', `quoted` or bare word
local function token(s)
  s = s:match("^%s*(.*)$")
  local q = s:sub(1, 1)
  if q == '"' or q == "'" or q == "`" then
    local e = s:find(q, 2, true)
    return e and s:sub(2, e - 1) or s:sub(2), e and s:sub(e + 1) or ""
  end
  local w, rest = s:match("^(%S*)(.*)$")
  return w, rest
end

local function basename(p) return (p or ""):match("([^/\\]+)$") or p or "" end

-- subproject source of a take (sections / reversed sources wrap it)
local function rpp_source(take)
  local src = take and r.GetMediaItemTake_Source(take)
  while src do
    if r.GetMediaSourceType(src, "") == "RPP_PROJECT" then return src end
    src = r.GetMediaSourceParent(src)
  end
end

-- ---------------------------------------------------------------- subproject contents
-- returns { items = { {s, e, name}, ... }, start = time of the =START marker (or 0) }

local cache = {}

local function from_open_tab(path)
  local i = 0
  while true do
    local proj, fn = r.EnumProjects(i)
    if not proj then return end
    if norm(fn) == path then
      local res = { items = {}, start = 0 }
      for k = 0, r.CountMediaItems(proj) - 1 do
        local it = r.GetMediaItem(proj, k)
        local tk = r.GetMediaItemTake(it, 0) -- original take: RX / apply FX add "copy 001" / "render 001" takes
        local src = tk and r.GetMediaItemTake_Source(tk)
        if src and r.GetMediaSourceType(src, "") ~= "EMPTY" then -- empty items (NVK's region items) are skipped
          local nm = r.GetTakeName(tk)
          if nm == "" then nm = basename(r.GetMediaSourceFileName(src, "")) end
          local s = r.GetMediaItemInfo_Value(it, "D_POSITION")
          res.items[#res.items + 1] = { s = s, e = s + r.GetMediaItemInfo_Value(it, "D_LENGTH"), name = nm }
        end
      end
      local m = 0
      while true do
        local ok, isrgn, pos, _, name = r.EnumProjectMarkers3(proj, m)
        if ok == 0 then break end
        if not isrgn and name == "=START" then res.start = pos end
        m = m + 1
      end
      return res
    end
    i = i + 1
  end
end

local function from_file(path)
  local f = io.open(path, "r")
  if not f then return end
  local res = { items = {}, start = 0 }
  local depth, item_depth, it, take_sel = 0, nil, nil, false
  for line in f:lines() do
    local l = line:match("^%s*(.-)%s*$")
    if l:sub(1, 1) == "<" then
      depth = depth + 1
      if l:match("^<ITEM") then
        item_depth = depth
        it = { s = 0, len = 0, names = {}, ti = 1, sel = 1, src = nil, audio = false }
      elseif it and l:match("^<SOURCE") and not l:match("^<SOURCE%s+EMPTY") then
        it.audio = true
      end
    elseif l == ">" then
      if it and depth == item_depth then
        if it.audio then -- empty items (NVK's region items) are skipped
          local nm = it.names[1] or "" -- original take, not the active one (RX / apply FX takes)
          if nm == "" then nm = basename(it.src) end
          res.items[#res.items + 1] = { s = it.s, e = it.s + it.len, name = nm }
        end
        it, item_depth = nil, nil
      end
      depth = depth - 1
    elseif it then
      if depth == item_depth then
        local key, rest = l:match("^(%S+)%s*(.*)$")
        if key == "POSITION" then it.s = tonumber(rest:match("^%S+")) or 0
        elseif key == "LENGTH" then it.len = tonumber(rest:match("^%S+")) or 0
        elseif key == "NAME" then it.names[it.ti] = (token(rest))
        elseif key == "TAKE" then
          it.ti = it.ti + 1
          if rest:match("SEL") then it.sel = it.ti end
        end
      elseif not it.src then
        local key, rest = l:match("^(%S+)%s*(.*)$")
        if key == "FILE" then it.src = (token(rest)) end
      end
    else
      local key, rest = l:match("^(%S+)%s*(.*)$")
      if key == "MARKER" then
        -- MARKER idx pos name flags ...
        local _, a = token(rest)
        local pos, b = token(a)
        local name = token(b)
        if name == "=START" then res.start = tonumber(pos) or 0 end
      end
    end
  end
  f:close()
  return res
end

local function subproject(path)
  local key = norm(path)
  if cache[key] == nil then cache[key] = from_open_tab(key) or from_file(path) or false end
  return cache[key] or nil
end

-- ---------------------------------------------------------------- main

local targets = {}
local nsel = r.CountSelectedMediaItems(0)
local count = nsel > 0 and nsel or r.CountMediaItems(0)
for i = 0, count - 1 do
  local it = nsel > 0 and r.GetSelectedMediaItem(0, i) or r.GetMediaItem(0, i)
  local tk = r.GetActiveTake(it)
  local src = rpp_source(tk)
  if src then targets[#targets + 1] = { item = it, take = tk, path = r.GetMediaSourceFileName(src, "") } end
end

if #targets == 0 then
  r.ShowMessageBox("No subproject item " .. (nsel > 0 and "in the selection." or "in the project."),
    "Rename subproject pieces", 0)
  return
end

local renamed, skipped = 0, {}
r.Undo_BeginBlock()
for _, t in ipairs(targets) do
  local sub = subproject(t.path)
  local cur = r.GetTakeName(t.take)
  if not sub then
    skipped[#skipped + 1] = cur .. ": cannot read " .. t.path
  else
    local rate = r.GetMediaItemTakeInfo_Value(t.take, "D_PLAYRATE")
    local offs = r.GetMediaItemTakeInfo_Value(t.take, "D_STARTOFFS")
    local len = r.GetMediaItemInfo_Value(t.item, "D_LENGTH")
    local a = sub.start + offs
    local b = a + len * rate
    local best, bov = nil, 0
    for _, x in ipairs(sub.items) do
      local ov = math.min(b, x.e) - math.max(a, x.s)
      if ov > bov + 1e-9 then best, bov = x, ov end
    end
    if best and best.name ~= "" then
      if best.name ~= cur then
        r.GetSetMediaItemTakeInfo_String(t.take, "P_NAME", best.name, true)
        renamed = renamed + 1
      end
    else
      skipped[#skipped + 1] = string.format("%s: no item under %.3f - %.3f s in %s", cur, a, b, basename(t.path))
    end
  end
end
r.Undo_EndBlock("Rename subproject pieces after their items", -1)
r.UpdateArrange()

if #skipped > 0 then
  r.ShowConsoleMsg(string.format("Rename subproject pieces: %d renamed, %d skipped\n  %s\n",
    renamed, #skipped, table.concat(skipped, "\n  ")))
end
