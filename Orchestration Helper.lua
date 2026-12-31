--[[
  Orchestration Helper
  ====================
  A local, offline orchestration encyclopaedia for REAPER.

  Type the name of an instrument, a section or a composer and get the doublings,
  pairings and combinations that the standard orchestration literature agrees on
  - every item carrying a citation back to its source.

  Reads two databases from its own folder: orchestration_data.lua (instruments,
  sections, cross-group topics) and orchestration_composers.lua (composers,
  optional). orchestration_look.lua, beside them, has the themes.

  Requires nothing but REAPER itself: no internet connection, no extensions,
  no SWS, no ReaImGui. Drawing uses REAPER's built-in gfx API.

  Keys
  ----
    type            search
    Up / Down       move through the matches
    Enter           open the highlighted match
    Esc             clear the box (again: back to the index)
    Backspace       delete; Left / Right move the caret
    Alt + Left      back
    mouse wheel     scroll
    PgUp / PgDn     scroll a page
    F1              help
    Tab / Shift+Tab move between buttons, families and names (Return or
                    Space presses the one ringed)
    Ctrl + D        add the page to Favourites, or remove it (Cmd on a Mac)
    Ctrl + = / - / 0  text bigger, smaller, back to 100% (Cmd on a Mac)
]]--

------------------------------------------------------------------------------
-- BOOTSTRAP
------------------------------------------------------------------------------

local _, SCRIPT_FILE = reaper.get_action_context()
local SEP = package.config:sub(1, 1)
SCRIPT_FILE = tostring(SCRIPT_FILE or "")
local SCRIPT_DIR = SCRIPT_FILE:match("^(.*)[/\\]")
if not SCRIPT_DIR or SCRIPT_DIR == "" then
  -- Not launched from a file we can locate (unusual); fall back to the
  -- Scripts folder of the resource path.
  SCRIPT_DIR = reaper.GetResourcePath() .. SEP .. "Scripts"
end
local DATA_FILE = SCRIPT_DIR .. SEP .. "orchestration_data.lua"

local ok, DATA = pcall(dofile, DATA_FILE)
if not ok or type(DATA) ~= "table" or type(DATA.ENTRIES) ~= "table" then
  reaper.ShowMessageBox(
    "Orchestration Helper couldn’t load its database.\n\n" ..
    "Put “orchestration_data.lua” in the same folder as the script, then run " ..
    "it again. It should be here:\n" .. DATA_FILE .. "\n\n" ..
    (type(DATA) == "string" and ("Details: " .. DATA) or ""),
    "Orchestration Helper", 0)
  return
end

-- The themes and the fades. Without the file the window is as it always was.
local okLook, Look = pcall(dofile, SCRIPT_DIR .. SEP .. "orchestration_look.lua")
if not okLook or type(Look) ~= "table" then Look = nil end

local ENTRIES = DATA.ENTRIES
local SOURCES = DATA.SOURCES

-- Optional second database: composers. The script works without it.
do
  local extra_file = SCRIPT_DIR .. SEP .. "orchestration_composers.lua"
  local ok2, EXTRA = pcall(dofile, extra_file)
  if ok2 and type(EXTRA) == "table" then
    for _, en in ipairs(EXTRA.ENTRIES or {}) do ENTRIES[#ENTRIES + 1] = en end
    for tag, src in pairs(EXTRA.SOURCES or {}) do
      if SOURCES[tag] == nil then SOURCES[tag] = src end
    end
  end
end

------------------------------------------------------------------------------
-- INDEX
------------------------------------------------------------------------------

local BY_ID, KEYS = {}, {}

-- Accented letters as their plain ones, so "Dvořák" and "dvorak" are the same
-- search. Bytes, not patterns over characters: Lua's %w and lower() know ASCII.
local PLAIN = {}
for plain, list in pairs{
  a = "àáâãäåāăąÀÁÂÃÄÅĀĂĄ", ae = "æÆ", c = "çćĉċčÇĆĈĊČ", d = "ďđðĎĐÐ",
  e = "èéêëēĕėęěÈÉÊËĒĔĖĘĚ", g = "ĝğġģĜĞĠĢ", h = "ĥħĤĦ",
  i = "ìíîïĩīĭįıÌÍÎÏĨĪĬĮİ", j = "ĵĴ", k = "ķĶ", l = "ĺļľŀłĹĻĽĿŁ",
  n = "ñńņňÑŃŅŇ", o = "òóôõöøōŏőÒÓÔÕÖØŌŎŐ", oe = "œŒ", r = "ŕŗřŔŖŘ",
  s = "śŝşšŚŜŞŠ", ss = "ß", t = "ţťŧŢŤŦ", u = "ùúûüũūŭůűųÙÚÛÜŨŪŬŮŰŲ",
  w = "ŵŴ", y = "ýÿŷÝŶŸ", z = "źżžŹŻŽ" } do
  for ch in list:gmatch("[\xC3-\xC5][\x80-\xBF]") do PLAIN[ch] = plain end
end
local function unaccent(s)
  s = tostring(s)
  if not s:find("[\xC3-\xCD]") then return s end
  s = s:gsub("\xCC[\x80-\xBF]", ""):gsub("\xCD[\x80-\xAF]", "")  -- combining marks
  return (s:gsub("[\xC3-\xC5][\x80-\xBF]", PLAIN))
end

-- Fold a string down to bare lowercase letters and digits so that
-- "Cor Anglais", "cor-anglais" and "COR ANGLAIS!" all match.
local function fold(s)
  return (unaccent(s):lower():gsub("[^%w]+", ""))
end
-- Same, but keep single spaces, for word-by-word matching.
local function foldw(s)
  local t = unaccent(s):lower():gsub("[^%w]+", " ")
  return (t:gsub("^%s+", ""):gsub("%s+$", ""))
end

for i, en in ipairs(ENTRIES) do
  en.index = i
  BY_ID[en.id] = en
  local seen = {}
  -- pen(alty) keeps a family-name hit from beating an entry's own name: typing
  -- "strings" must land on the String Section, not on whichever instrument of
  -- that family happens to sort first.
  local function addkey(s, pen)
    local f = fold(s)
    if #f > 0 and not seen[f] then
      seen[f] = true
      KEYS[#KEYS + 1] = { key = f, words = foldw(s), entry = en, pen = pen or 0 }
    end
  end
  addkey(en.name)
  addkey(en.id)
  for _, a in ipairs(en.aliases or {}) do addkey(a) end
  -- The family name is searchable too ("brass", "woodwind" ...), but weakly.
  if en.family then addkey(en.family, 25) end
end

-- Composer entries name the instruments they are known for; turn that round so
-- each instrument page can list the composers worth studying for it. Doing it
-- here means the association is written once, in the composer entry.
for _, en in ipairs(ENTRIES) do
  for _, iid in ipairs(en.instruments or {}) do
    local target = BY_ID[iid]
    if target and target ~= en then
      target.composers = target.composers or {}
      target.composers[#target.composers + 1] = en.id
    end
  end
end

-- Levenshtein distance, capped: we only care about "within 2 typos".
local function editdist(a, b, cap)
  local la, lb = #a, #b
  if math.abs(la - lb) > cap then return cap + 1 end
  local prev, cur = {}, {}
  for j = 0, lb do prev[j] = j end
  for i = 1, la do
    cur[0] = i
    local best = cur[0]
    local ca = a:byte(i)
    for j = 1, lb do
      local cost = (ca == b:byte(j)) and 0 or 1
      local v = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
      cur[j] = v
      if v < best then best = v end
    end
    if best > cap then return cap + 1 end
    prev, cur = cur, prev
  end
  return prev[lb]
end

-- THE TEXT OF THE ENTRIES, for words that are no entry's name: "mute", "trill".

-- Bring a word to its stem, so "mute" finds "muted" and "horn" finds "horns".
-- Crude, but both sides go through it, so it only has to be consistent.
local STEMS = {}
local function stem(w)
  local s = STEMS[w]
  if s then return s end
  s = w
  for _, suffix in ipairs{ "ing", "ed", "es", "s" } do
    local cut = s:sub(1, -#suffix - 1)
    if #cut >= 3 and s:sub(-#suffix) == suffix and cut:find("[aeiouy]") then
      s = cut
      if #s > 3 and s:sub(-1) == s:sub(-2, -2) then s = s:sub(1, -2) end  -- stopp(ed)
      break
    end
  end
  if #s > 3 and s:sub(-1) == "e" then s = s:sub(1, -2) end
  STEMS[w] = s
  return s
end
local function stems(s)
  local out = {}
  for w in foldw(s):gmatch("%S+") do out[#out + 1] = stem(w) end
  return " " .. table.concat(out, " ") .. " "
end

-- The same technique under another name. Translations and abbreviations only: a
-- word here must mean the word it points to, never merely suggest it.
local SYNONYMS = {
  consordino = "muted", consordini = "muted", consord = "muted",
  sordino = "muted", sordini = "muted", sord = "muted",
  gliss = "glissando", glissandi = "glissando", trem = "tremolo",
  sulpont = "sul ponticello", flatterzunge = "flutter", frullato = "flutter",
  gestopft = "stopped", bouche = "stopped",
}
local SMALL_WORDS = { a = true, an = true, ["and"] = true, ["for"] = true,
  ["in"] = true, of = true, on = true, the = true, to = true, with = true }

-- Every heading, item, fact and summary, stemmed. Built the first time a search
-- needs it, then kept: a search for a name never pays for it.
local PASSAGES
local function passages()
  if PASSAGES then return PASSAGES end
  PASSAGES = {}
  for _, en in ipairs(ENTRIES) do
    local list = {}
    local function add(score, text, where, item)
      list[#list + 1] = { score = score, text = stems(text),
                          raw = " " .. foldw(text) .. " ", where = where, item = item }
    end
    add(54, en.summary or "")
    for _, f in ipairs(en.facts or {}) do add(54, f[1] .. " " .. f[2], f[1]) end
    for _, sec in ipairs(en.sec or {}) do
      add(50, sec[1], sec[1])
      for _, it in ipairs(sec[2]) do
        add(52, it[1], sec[1], it[1])
        add(56, it[1] .. " " .. (it[2] or ""), sec[1], it[1])
      end
    end
    PASSAGES[#PASSAGES + 1] = { entry = en, list = list }
  end
  return PASSAGES
end

-- Bid for every entry whose text has all the query's words in one passage: a
-- heading beats an item's label, which beats a mention. Within each, the entry
-- that says more about it comes first, and an instrument or topic comes before
-- a composer. `partial` lets the last word be only the start of one. Returns
-- true if the words stand in the text exactly as typed, so aren't misspelt.
local function search_text(qw, bid, partial)
  qw = SYNONYMS[(qw:gsub(" ", ""))] or qw
  local words = {}
  for w in qw:gmatch("%S+") do
    if not SMALL_WORDS[w] then words[#words + 1] = w end
  end
  if #words == 0 then return false end
  local exact = false
  local function has(p)
    for i, w in ipairs(words) do
      if partial and i == #words then
        if not p.raw:find(" " .. w, 1, true) then return false end
      elseif not p.text:find(" " .. stem(w) .. " ", 1, true) then
        return false
      end
    end
    return true
  end
  for _, page in ipairs(passages()) do
    local first, n = nil, 0
    for _, p in ipairs(page.list) do
      if has(p) then
        n = n + 1
        if not exact then
          exact = true
          for _, w in ipairs(words) do
            if not p.raw:find(" " .. w .. " ", 1, true) then exact = false end
          end
        end
        if not first or p.score < first.score then first = p end
      end
    end
    if first then
      local composer = (page.entry.family or ""):find("Composers", 1, true)
      bid(page.entry, first.score + (partial and 20 or 0)
                      + (composer and 1 or 0) - math.min(n, 9) / 10, first)
    end
  end
  return exact
end

-- Rank every entry against the query. Lower score = better. Also returns, for
-- each entry found by its text rather than its name, the passage that matched.
--   0-48   its name, an alias or its family
--   49     a name one typo away, if the words as typed are nowhere in the text
--   50-57  its text: heading, label, summary, detail
--   59     the middle of a name ("low" in "glowing")
--   60-63  a name with a typo or two
--   70-77  its text, the last word half typed
local function search(query)
  local q = fold(query)
  local qw = foldw(query)
  if #q == 0 then return {}, {} end

  local best, why = {}, {}   -- entry.index -> score; entry.id -> passage
  local function bid(en, score, passage)
    local k = en.index
    if best[k] == nil or score < best[k] then
      best[k] = score
      why[en.id] = passage
    end
  end

  local named = false        -- did the query name something?
  local weak = {}            -- typos, and hits in the middle of a word
  for _, k in ipairs(KEYS) do
    local key, words, pen = k.key, k.words, k.pen
    if key == q then
      bid(k.entry, 0 + pen); named = true             -- exact
    elseif key:sub(1, #q) == q then
      bid(k.entry, 10 + pen + (#key - #q) / 100)      -- key starts with query
      named = true
    elseif #key > 2 and q:sub(1, #key) == key and #key >= #q * 0.6 then
      -- query starts with the key, and the key is most of the query, so
      -- "bass" does not claim a query of "bassson"
      bid(k.entry, 24 + pen); named = true
    elseif key:find(q, 1, true) then
      local s = 30 + pen + (#key - #q) / 100          -- key contains query
      if (" " .. words):find(" " .. qw, 1, true) then
        bid(k.entry, s); named = true
      else
        weak[#weak + 1] = { k.entry, s, 59 + pen / 100 }
      end
    else
      -- every query word appears somewhere in the key's words
      local all, n = true, 0
      for w in qw:gmatch("%S+") do
        n = n + 1
        if not words:find(w, 1, true) then all = false end
      end
      if all and n > 0 then
        bid(k.entry, 34 + pen); named = true
      elseif #q >= 4 then
        local d = editdist(q, key, 2)                 -- typo tolerance
        if d <= 2 then
          weak[#weak + 1] = { k.entry, 40 + pen + d, 60 + pen / 100 + d, d }
        end
      end
    end
  end

  -- Nothing by that name: read the text before guessing at a typo, or "mute" is
  -- taken for a misspelt flute.
  -- Only words the text really has get that benefit: "bels" is a typo.
  local exact = not named and #q >= 3 and search_text(qw, bid)
  for _, w in ipairs(weak) do
    local s = named and w[2] or w[3]
    if not named and not exact and w[4] == 1 then s = 49 + (s - 61) end
    bid(w[1], s)
  end
  if next(best) == nil and #q >= 4 then search_text(qw, bid, true) end

  local out = {}
  for idx, score in pairs(best) do out[#out + 1] = { e = ENTRIES[idx], s = score } end
  table.sort(out, function(a, b)
    if a.s ~= b.s then return a.s < b.s end
    return a.e.name < b.e.name
  end)
  local res = {}
  for i = 1, math.min(#out, 40) do res[i] = out[i].e end
  return res, why
end

------------------------------------------------------------------------------
-- COMPARING TWO INSTRUMENTS (ADR 0018)
------------------------------------------------------------------------------

-- "English Horn (Cor Anglais)" -> "English Horn"
local function short(en)
  return (en.name:gsub("%s*%b()", ""):gsub(" in the Orchestra$", ""))
end

-- Every way the text names an instrument -> its id. The longest name wins, so
-- "Eng horn" is never a horn. Words that usually mean something else in a
-- sentence (a bass line, the marking piano) are left out.
local NAMES, LONGEST = {}, 1
do
  local vague = { bass = true, contra = true, piano = true, drums = true,
                  cor = true, keyboard = true }
  local function name(s, id)
    s = foldw(s)
    if s == "" or vague[s] then return end
    NAMES[s] = NAMES[s] or id
    local _, spaces = s:gsub(" ", "")
    LONGEST = math.max(LONGEST, spaces + 1)
  end
  for _, en in ipairs(ENTRIES) do
    if en.kind == "instrument" then
      name(short(en), en.id)
      for _, a in ipairs(en.aliases or {}) do name(a, en.id) end
    end
  end
  for s, id in pairs{ fag = "bassoon", ["d basses"] = "doublebass",
      ["english horns"] = "englishhorn", ["bass clarinets"] = "bassclarinet",
      ["contrabass trombone"] = "trombone", ["side drums"] = "sidedrum" } do
    name(s, id)
  end
end

-- The set of instruments a text names.
local function named_in(text)
  local words, found = {}, {}
  for w in foldw(text):gmatch("%S+") do words[#words + 1] = w end
  local i = 1
  while i <= #words do
    local step = 1
    for n = math.min(LONGEST, #words - i + 1), 1, -1 do
      local id = NAMES[table.concat(words, " ", i, i + n - 1)]
      if id then
        found[id] = true
        step = n
        break
      end
    end
    i = i + step
  end
  -- the instrument, not the marking: only in a list of what is combined
  if text:find("+", 1, true) and foldw(text):find("%f[%w]piano%f[%W]") then
    found.piano = true
  end
  return found
end

-- What the pages say about two instruments together: a list of
-- { title, items = {{label, detail, cite}} }, warnings last. An item counts when
-- its label names the other instrument; one that only mentions it in passing
-- goes under a heading that says so.
local function together(a, b)
  local groups, by_title, seen = {}, {}, {}
  local PASSING = "Also mentioned together"
  local function warns(title) return title:lower():find("sparingly", 1, true) end
  -- `from` is the entry the item is on. Both pages often carry the same advice:
  -- the same instruments from the same place in the same source, met again on
  -- another page, is one item, and the fuller wording stays. A warning is never
  -- folded into a suggestion.
  local function add(title, label, it, from)
    local names = named_in(it[1])
    names[from.id] = from.kind == "instrument" or names[from.id]
    local ids = {}
    for id in pairs(names) do ids[#ids + 1] = id end
    table.sort(ids)
    local cite = (it[3] or ""):match("^%u+ p%.%d+") or (it[3] or ""):match("^[^;]*")
    local key = table.concat(ids, " ") .. "|" .. cite .. "|" .. tostring(warns(title))
    local had = seen[key]
    if had and had.from ~= from then
      if #(it[2] or "") > #(had.item[2] or "") then
        had.item[1], had.item[2], had.item[3] = label, it[2], it[3]
      end
      return
    end
    local g = by_title[title]
    if not g then
      g = { title = title, items = {} }
      by_title[title] = g
      groups[#groups + 1] = g
    end
    local item = { label, it[2], it[3] }
    g.items[#g.items + 1] = item
    seen[key] = { from = from, item = item }
  end
  local function scan(passing)
    for _, pair in ipairs{ { a, b }, { b, a } } do
      local here, other = pair[1], pair[2]
      for _, sec in ipairs(here.sec or {}) do
        for _, it in ipairs(sec[2]) do
          local label = named_in(it[1])
          local detail = named_in(it[2] or "")
          if (passing and detail[other.id] and not label[other.id])
             or (not passing and label[other.id]) then
            local text = it[1]
            if text:sub(1, 1) == "+" then
              text = label[here.id] and text:gsub("^%+%s*", "") or short(here) .. " " .. text
            elseif not label[here.id] then text = short(here) .. ": " .. text end
            add(passing and not warns(sec[1]) and PASSING or sec[1], text, it, here)
          end
        end
      end
    end
    -- the pages about combining, where nothing says whose page it is
    for _, en in ipairs(ENTRIES) do
      if en.family == "Combining" or en.kind == "section" then
        for _, sec in ipairs(en.sec or {}) do
          for _, it in ipairs(sec[2]) do
            local f = named_in(it[1])
            if not passing and f[a.id] and f[b.id] then add(sec[1], it[1], it, en) end
          end
        end
      end
    end
  end
  scan(false)
  scan(true)
  local out = {}
  for _, w in ipairs{ false, true } do
    for _, g in ipairs(groups) do
      if g.title ~= PASSING and (warns(g.title) ~= nil) == w then out[#out + 1] = g end
    end
    if not w and by_title[PASSING] then out[#out + 1] = by_title[PASSING] end
  end
  return out
end

-- How the two weigh against each other: the balance ratio where it covers both
-- (`ratio` in the data), else what the balance page says of the one it doesn't.
local function strength(a, b)
  local out = {}
  if a.ratio and b.ratio then
    local x, y = a.ratio, b.ratio
    while y ~= 0 do x, y = y, x % y end           -- x: greatest common divisor
    local function count(n, en)
      if en.family == "Strings" then
        return ("%d %s section%s"):format(n, short(en), n == 1 and "" or "s")
      end
      return ("%d %s%s"):format(n, short(en), n == 1 and "" or "s")
    end
    out[1] = { count(math.floor(b.ratio / x), a) .. " = " .. count(math.floor(a.ratio / x), b),
      ("In forte, worked out from the balance ratio: %s counts %d and %s counts %d.")
        :format(short(a), a.ratio, short(b), b.ratio), "IDIO Dynamics and Balance" }
    if (a.family == "Strings") ~= (b.family == "Strings") then
      out[2] = { "In piano", "One whole string section equals one wind instrument. Both " ..
        "figures assume a medium-sized body of strings.", "RK p.33" }
    end
    return out
  end
  local page = BY_ID.balance
  for _, sec in ipairs(page and page.sec or {}) do
    for _, it in ipairs(sec[2]) do
      local f = named_in(it[1] .. " " .. (it[2] or ""))
      if (not a.ratio and f[a.id]) or (not b.ratio and f[b.id]) then
        out[#out + 1] = it
      end
    end
  end
  return out
end

-- "oboe vs clarinet", "compare oboe and clarinet" -> the two entries, or nil.
local function parse_comparison(query)
  local q = " " .. foldw(query) .. " "
  local x, y = q:match("^(.-) vs (.+)$")
  if not x then x, y = q:match("^(.-) versus (.+)$") end
  if not x then
    local rest = q:match("^ compare (.+)$")
    if rest then
      for _, word in ipairs{ " with ", " to ", " and " } do
        local i, j = rest:find(word, 1, true)
        if i then x, y = rest:sub(1, i), rest:sub(j); break end
      end
    end
  end
  if not x then return end
  local function instrument(s)
    for _, en in ipairs((search((s:gsub("^ compare ", ""))))) do
      if en.kind == "instrument" then return en end
    end
  end
  local a, b = instrument(x), instrument(y)
  if a and b and a ~= b then return a, b end
end

------------------------------------------------------------------------------
-- THEME
------------------------------------------------------------------------------

-- The shared scheme, carried over from Starting Blocks: a dark cool-grey ground,
-- a light grey for controls raised off it, and one yellow for whatever is
-- switched on. See COLOUR.md for the full ramp and the reasoning.
--
-- Two rules from that file that are easy to lose here:
--
--   R < G < B holds in every grey. A neutral grey at the same lightness looks
--   correct in a diff and only reads as flat once it is on screen beside the
--   yellow. The suite checks the bias so it cannot be lost by accident.
--
--   The accent is spent only on the state that is *on* - the header button for
--   the current view, and the selected match chip. Nothing decorative takes it,
--   which is what makes it read at a glance. Item labels and section headers
--   used to be amber and blue; they now come off the ramp instead, so hierarchy
--   on an entry page rests on weight and lightness rather than hue.
local function hex(v)
  return { math.floor(v / 65536) % 256 / 255,
           math.floor(v / 256) % 256 / 255,
           v % 256 / 255 }
end

local C = {
  bg          = hex(0x23272E),   -- ground: the window behind everything
  panel       = hex(0x1B1F25),   -- header bar, footer, popups
  sunken      = hex(0x1A1D23),   -- chip rest, scrollbar track
  frame_hover = hex(0x22262D),   -- chip and fold hover
  panel2      = hex(0x2A2F37),   -- frame active
  line        = hex(0x3A404A),   -- separators and rules
  ink         = hex(0x14171C),   -- text on any light control
  text        = hex(0xDDE1E7),   -- body text
  head        = hex(0xBFC5CE),   -- section headers
  dim         = hex(0xBAC0C9),   -- secondary text: 8.2:1 on the ground
  faint       = hex(0xB0B6C0),   -- the quietest text, still 7.4:1 (ADR 0014)
  title       = hex(0xF2F4F7),   -- titles, item labels, hovered text
  control     = hex(0xA9AFBA),   -- button fill
  control_h   = hex(0xC0C6CF),   -- button hover
  control_a   = hex(0x8F96A2),   -- button held
  grab        = hex(0x6D7581),   -- scrollbar grab: 3.6:1 on its track (#585F6B was 2.6:1)
  edge        = hex(0x6D7581),   -- chip and search-box outline: 3.2:1 on the ground
  accent      = hex(0xFFF200),   -- whatever is switched on
  warn        = hex(0xD2483F),   -- "use sparingly" rule; never a shade of the accent
  warn_text   = hex(0xFF9E96),   -- the same warning in words: 7.6:1, the red is 3.4:1
}

-- A colour of C's, in the chosen theme (kept: a page draws the same few over and over).
local themed, themedFor = {}, 0
local function shown(c)
  if not Look or Look.theme == 0 then return c end
  if themedFor ~= Look.theme then themed, themedFor = {}, Look.theme end
  local t = themed[c]
  if not t then t = { Look.turn3(c[1], c[2], c[3]) }; themed[c] = t end
  return t
end
local function setcol(c, a)
  c = shown(c)
  gfx.set(c[1], c[2], c[3], a or 1)
end

-- The system's own face where it can be had (Apple's Typography page): San
-- Francisco on a Mac, Segoe UI on Windows. gfx takes a face by name and quietly
-- substitutes another when the name is unknown, so each is asked for and
-- gfx.getfont() says what was really given; if it is not the one asked for,
-- the old face stays (Transient Shuffler's pick_font, in Lua). Picked once,
-- after gfx.init, because getfont needs the window.
local FONTFACE
local function pick_font()
  local os = reaper.GetOS() or ""
  local tries, fallback
  if os:match("^Win") then
    tries, fallback = { { "Segoe UI", "segoe ui" } }, "Arial"
  elseif os:match("OSX") or os:match("macOS") then
    -- the system face reports itself under several names
    tries = { { ".AppleSystemUIFont", "system", "sf", "applesystemui" },
              { "SF Pro Text", "sf pro" } }
    fallback = "Helvetica"
  else
    tries, fallback = {}, "DejaVu Sans"
  end
  for _, t in ipairs(tries) do
    gfx.setfont(1, t[1], 14)
    local _, got = gfx.getfont()
    got = tostring(got or ""):lower()
    for i = 2, #t do
      if got:find(t[i], 1, true) then return t[1] end
    end
  end
  return fallback
end

-- Keys are named the way each system writes them: the Mac's symbols there
-- (Ctrl is Command on a Mac, see CLAUDE.md), words elsewhere.
local MAC = (function()
  local os = reaper.GetOS() or ""
  return os:match("OSX") ~= nil or os:match("macOS") ~= nil
end)()
local KEYNAME = MAC and {
  updown = "↑ ↓", leftright = "← →", enter = "Return", del = "Delete",
  fwddel = "Forward Delete", altleft = "⌥←", ctrlright = "⌘→", ctrlleft = "⌘←",
  bigger = "⌘=", smaller = "⌘-", actual = "⌘0", favourite = "⌘D", backtab = "⇧Tab",
} or {
  updown = "Up / Down", leftright = "Left / Right", enter = "Enter",
  del = "Backspace", fwddel = "Delete", altleft = "Alt+Left",
  ctrlright = "Ctrl+Right", ctrlleft = "Ctrl+Left",
  bigger = "Ctrl+=", smaller = "Ctrl+-", actual = "Ctrl+0", favourite = "Ctrl+D", backtab = "Shift+Tab",
}

local F = { TITLE = 1, HEAD = 2, LABEL = 3, BODY = 4, SMALL = 5, INPUT = 6, SUB = 7 }
-- Everything is measured through S(), so one number scales the whole window:
-- the display's pixel density times the Text Size the user chose (ADR 0014).
local TEXT_SIZES = { 100, 125, 150, 200 }
local RETINA, TEXTSIZE = 1, 1     -- TEXTSIZE indexes TEXT_SIZES
local SCALE = 1

local function initfonts()
  local s = SCALE
  FONTFACE = FONTFACE or pick_font()
  gfx.setfont(F.TITLE, FONTFACE, math.floor(21 * s), string.byte("b"))
  gfx.setfont(F.HEAD,  FONTFACE, math.floor(12 * s), string.byte("b"))
  gfx.setfont(F.LABEL, FONTFACE, math.floor(14 * s), string.byte("b"))
  gfx.setfont(F.BODY,  FONTFACE, math.floor(14 * s))
  gfx.setfont(F.SMALL, FONTFACE, math.floor(11 * s))
  gfx.setfont(F.INPUT, FONTFACE, math.floor(17 * s))
  gfx.setfont(F.SUB,   FONTFACE, math.floor(13 * s))
  gfx.setfont(F.BODY)
end

local function S(n) return math.floor(n * SCALE + 0.5) end

local function rescale()
  SCALE = RETINA * TEXT_SIZES[TEXTSIZE] / 100
  initfonts()
end

------------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------------

local EXT = "OrchestrationHelper"

local st = {
  query    = "",
  caret    = 0,
  sugg     = {},
  sel      = 1,
  entry    = nil,
  view     = "index",      -- "index" | "entry" | "help" | "sources" |
                           -- "compare" (entry, other) | "pick" (entry)
  other    = nil,          -- the second instrument of a comparison
  scroll   = 0,
  maxscroll= 0,
  history  = {},
  dirty    = true,
  laidout_w= -1,
  rows     = {},
  hot      = {},
  blink    = 0,
  open     = {},         -- index view: family name -> true when expanded
  focus    = nil,        -- key of the control Tab has ringed, nil when none
  focusables = {},       -- what Tab can reach, rebuilt every frame
  menu_closed = -1,      -- when the Options menu last closed
}

local function set_text_size(i)
  i = math.max(1, math.min(#TEXT_SIZES, i))
  if i == TEXTSIZE then return end
  TEXTSIZE = i
  rescale()
  st.dirty = true
  reaper.SetExtState(EXT, "textsize", tostring(TEXT_SIZES[i]), true)
end

local function load_text_size()
  local pct = tonumber(reaper.GetExtState(EXT, "textsize"))
  TEXTSIZE = 1
  for i, p in ipairs(TEXT_SIZES) do
    if p == pct then TEXTSIZE = i end
  end
end

local function go(view, entry, remember)
  if remember and st.view == "entry" and st.entry then
    st.history[#st.history + 1] = { st.entry.id }
  elseif remember and st.view == "compare" then
    st.history[#st.history + 1] = { st.entry.id, st.other.id }
  end
  if #st.history > 60 then table.remove(st.history, 1) end
  st.view = view
  st.entry = entry
  st.scroll = 0
  st.dirty = true
end

local function openid(id)
  local en = BY_ID[id]
  if en then go("entry", en, true) end
end

local function compare(a, b)
  go("compare", a, true)
  st.other = b
end

local function back()
  local was = table.remove(st.history)
  if was then
    st.view, st.entry, st.other = was[2] and "compare" or "entry",
                                  BY_ID[was[1]], BY_ID[was[2]]
    st.scroll, st.dirty = 0, true
  else
    st.query, st.caret, st.sugg, st.sel = "", 0, {}, 1
    go("index", nil, false)
  end
end

-- Which index families are expanded. Stored as a tab-separated list of family
-- names, so a family added later simply starts closed rather than inheriting
-- some neighbour's saved bit.
local function save_open()
  local names = {}
  for f, on in pairs(st.open) do
    if on then names[#names + 1] = f end
  end
  table.sort(names)
  reaper.SetExtState(EXT, "open", table.concat(names, "\t"), true)
end

local function load_open()
  st.open = {}
  local saved = reaper.GetExtState(EXT, "open") or ""
  for f in saved:gmatch("[^\t]+") do st.open[f] = true end
end

local function toggle_family(f)
  st.open[f] = not st.open[f] or nil
  st.dirty = true
  save_open()
end

-- Every family at once. `on` false closes them all, which is the first-run
-- state: the window opens as the search box over a short list of families.
local function set_all_families(on)
  st.open = {}
  if on then
    for _, en in ipairs(ENTRIES) do st.open[en.family or "Other"] = true end
  end
  st.scroll = 0
  st.dirty = true
  save_open()
end

-- FAVOURITES AND RECENT (ADR 0019). Two saved lists of pages: an entry's id, or
-- "id/id" for a comparison, whichever way round it was asked for. A saved page
-- that isn't in the databases today (no composers file, say) stays in the list
-- and is only not shown.
local RECENT_MAX, RECENT_AFTER = 8, 2      -- pages kept; seconds before one counts
local saved = { favourites = {}, recent = {} }

local function load_saved()
  for name in pairs(saved) do
    saved[name] = {}
    for key in (reaper.GetExtState(EXT, name) or ""):gmatch("[^\t]+") do
      table.insert(saved[name], key)
    end
  end
end
local function store(name)
  reaper.SetExtState(EXT, name, table.concat(saved[name], "\t"), true)
end
local function find_saved(name, key)
  for i, k in ipairs(saved[name]) do if k == key then return i end end
end

-- The page being shown, as a saved list writes it; nil if it isn't one to keep.
local function page_key()
  if st.view == "entry" and st.entry then return st.entry.id end
  if st.view == "compare" then
    local a, b = st.entry.id, st.other.id
    return a < b and a .. "/" .. b or b .. "/" .. a
  end
end

local function toggle_favourite()
  local key = page_key()
  if not key then return end
  local i = find_saved("favourites", key)
  if i then table.remove(saved.favourites, i)
  else table.insert(saved.favourites, key) end
  store("favourites")
  st.dirty = true
end

-- A page counts as visited once it has been open a moment: searching shows a
-- page for every letter typed, and those aren't places anyone went.
local watched, since
local function note_recent()
  local key, now = page_key(), reaper.time_precise()
  if key ~= watched then watched, since = key, now end
  if not key or now - since < RECENT_AFTER or saved.recent[1] == key then return end
  local i = find_saved("recent", key)
  if i then table.remove(saved.recent, i) end
  table.insert(saved.recent, 1, key)
  while #saved.recent > RECENT_MAX do table.remove(saved.recent) end
  store("recent")
end

local function requery()
  local a, b = parse_comparison(st.query)
  if a then
    st.sugg, st.why, st.sel = {}, {}, 1
    st.view, st.entry, st.other = "compare", a, b
    st.scroll, st.dirty = 0, true
    return
  end
  st.sugg, st.why = search(st.query)
  st.sel = 1
  if #st.sugg > 0 then
    st.view, st.entry = "entry", st.sugg[1]
  elseif st.query == "" then
    st.view, st.entry = "index", nil
  else
    st.view, st.entry = "noresult", nil
  end
  st.scroll = 0
  st.dirty = true
end

------------------------------------------------------------------------------
-- LAYOUT
------------------------------------------------------------------------------

local rows        -- being built
local COL_R = 0   -- the right edge of the reading column, for citations
local function row(t) rows[#rows + 1] = t end

local function textw(s) return (gfx.measurestr(s)) end

-- Break a string into lines that fit maxw with the current font.
local function wrap(s, maxw)
  local out = {}
  s = tostring(s or "")
  if s == "" then return { "" } end
  local cur = ""
  for word in s:gmatch("%S+") do
    -- a single word wider than the column has to be split
    while textw(word) > maxw and #word > 1 do
      local cut = #word
      while cut > 1 and textw(word:sub(1, cut)) > maxw do cut = cut - 1 end
      if cur ~= "" then out[#out + 1] = cur; cur = "" end
      out[#out + 1] = word:sub(1, cut)
      word = word:sub(cut + 1)
    end
    local try = (cur == "") and word or (cur .. " " .. word)
    if textw(try) <= maxw or cur == "" then
      cur = try
    else
      out[#out + 1] = cur
      cur = word
    end
  end
  if cur ~= "" then out[#out + 1] = cur end
  if #out == 0 then out[1] = "" end
  return out
end

-- Emit wrapped text as a run of rows.
local function para(s, font, col, x, maxw, cite)
  gfx.setfont(font)
  local lh = gfx.texth + S(3)
  local lines = wrap(s, maxw)
  for i, ln in ipairs(lines) do
    row{ t = "text", s = ln, f = font, c = col, x = x, h = lh,
         cite = (i == 1) and cite or nil, right = COL_R }
  end
end

local function gap(h) row{ t = "gap", h = S(h) } end
local function rule(pad)
  row{ t = "rule", h = S(pad or 12) }
end

-- Chip rows: clickable pills that navigate to another entry.
local function chips(list, x, maxw, label)
  if #list == 0 then return end
  gfx.setfont(F.SUB)
  local ch = math.max(S(28), gfx.texth + S(8))   -- Apple's control height
  local padx = S(12)
  local gapx = S(12)                              -- and its spacing
  local cx, line = x, {}
  local function flush()
    if #line > 0 then
      row{ t = "chips", h = ch + S(12), items = line }
      line = {}
      cx = x
    end
  end
  for _, c in ipairs(list) do
    local w = textw(c.label) + padx * 2
    if cx + w > x + maxw and #line > 0 then flush() end
    line[#line + 1] = { label = c.label, x = cx, w = w, h = ch,
                        action = c.action or function() openid(c.id) end,
                        key = "c:" .. (#rows + 1) .. ":" .. c.id }
    cx = cx + w + gapx
  end
  flush()
end

local function header(s, maxw, x)
  gap(14)
  gfx.setfont(F.HEAD)
  local warn = s:lower():find("sparingly") ~= nil
  local col = warn and C.warn_text or C.head
  row{ t = "text", s = s:upper(), f = F.HEAD, c = col, x = x, h = gfx.texth + S(4) }
  -- The separator comes off the ramp, not from the header's own colour: a grey
  -- at 28% alpha over the ground is invisible. A warning keeps its red so the
  -- whole band still reads as one.
  row{ t = "hrule", h = S(7), x = x, w = maxw,
       c = warn and C.warn or C.line, a = warn and 0.7 or 1 }
end

-- A family header on the index that opens and closes. One row, drawn as a full
-- width band so the whole strip is the click target, not just the words.
local function fold(name, n, on, maxw, x)
  gap(8)
  gfx.setfont(F.HEAD)
  row{ t = "fold", name = name, n = n, on = on,
       x = x, w = maxw, h = gfx.texth + S(14) }
end

-- Build the row list for whatever the current view is.
-- True when every source an item cites is one that hasn't been read in full.
local function pending(cite)
  local found = false
  for word in (cite or ""):gmatch("%w+") do
    local s = SOURCES[word]
    if s and not s.pending then return false end
    found = found or s ~= nil
  end
  return found
end

-- An item list: label with its citation, the detail indented under it.
local function items(list, x, maxw)
  for _, it in ipairs(list) do
    local label, detail, cite = it[1], it[2], it[3]
    if pending(cite) then cite = cite .. " · Pending" end
    local citew = 0
    if cite and cite ~= "" then
      gfx.setfont(F.SMALL)
      citew = textw(cite) + S(14)
    end
    para(label, F.LABEL, C.title, x, maxw - citew, cite)  -- bold; detail below is lighter weight and indented
    if detail and detail ~= "" then
      para(detail, F.BODY, C.text, x + S(14), maxw - S(14))
    end
    gap(9)
  end
end

-- Two texts beside each other under one small heading; one above the other when
-- the window is too narrow (or its text too large) for two columns.
local function beside(key, sa, sb, a, b, x, maxw)
  if key then para(key:upper(), F.SMALL, C.faint, x, maxw) end
  local colw = math.floor((maxw - S(24)) / 2)
  if colw < S(220) then
    for _, one in ipairs{ { a, sa }, { b, sb } } do
      para(short(one[1]), F.LABEL, C.title, x, maxw)
      para(one[2] or "Not given.", F.SUB, one[2] and C.text or C.faint,
           x + S(14), maxw - S(14))
    end
  else
    gfx.setfont(F.SUB)
    local la, lb = wrap(sa or "Not given.", colw), wrap(sb or "Not given.", colw)
    for i = 1, math.max(#la, #lb) do
      row{ t = "pair", h = gfx.texth + S(3), f = F.SUB,
           a = la[i], ax = x, ac = sa and C.text or C.faint,
           b = lb[i], bx = x + colw + S(24), bc = sb and C.text or C.faint }
    end
  end
  gap(9)
end

local function favourite_chip()
  return { label = find_saved("favourites", page_key()) and "Remove from Favourites"
                   or "Add to Favourites",
           id = "favourite", action = toggle_favourite }
end

-- A saved list as chips on the index; nothing at all while it is empty.
local function layout_saved(title, name, x, maxw)
  local list = {}
  for _, key in ipairs(saved[name]) do
    local ia, ib = key:match("^(.-)/(.+)$")
    local a, b = BY_ID[ia or key], ib and BY_ID[ib]
    if name == "recent" and find_saved("favourites", key) then a = nil end
    if a and b then
      list[#list + 1] = { label = short(a) .. " and " .. short(b), id = key,
                          action = function() compare(a, b) end }
    elseif a and not ib then
      list[#list + 1] = { label = a.name, id = key }
      list[#list].action = function() openid(key) end
    end
  end
  if #list == 0 then return end
  if name == "recent" then
    list[#list + 1] = { label = "Clear Recent", id = "clear", action = function()
      saved.recent = {}
      store("recent")
      st.dirty = true
    end }
  end
  header(title, maxw, x)
  chips(list, x, maxw)
end

local function layout_compare(a, b, x, maxw)
  para(short(a) .. " and " .. short(b), F.TITLE, C.title, x, maxw)
  gap(6)
  chips({ { label = short(a), id = a.id }, { label = short(b), id = b.id },
          { label = "Compare Another…", id = "pick",
            action = function() go("pick", a, true) end },
          favourite_chip() }, x, maxw)

  local list = together(a, b)
  if #list == 0 then
    header("Together", maxw, x)
    para("The sources here don’t name these two together. That isn’t advice " ..
         "against it: check their registers and strength below.",
         F.BODY, C.text, x, maxw)
  end
  for _, g in ipairs(list) do
    header(g.title, maxw, x)
    items(g.items, x, maxw)
  end

  header("Relative strength", maxw, x)
  local power = strength(a, b)
  if #power == 0 then
    para("The sources here give no figure for this pair.", F.BODY, C.text, x, maxw)
  end
  items(power, x, maxw)

  header("Side by side", maxw, x)
  gfx.setfont(F.LABEL)
  local colw = math.floor((maxw - S(24)) / 2)
  if colw >= S(220) then
    row{ t = "pair", h = gfx.texth + S(8), f = F.LABEL, a = short(a), ax = x,
         ac = C.title, b = short(b), bx = x + colw + S(24), bc = C.title }
  end
  beside("In brief", a.summary, b.summary, a, b, x, maxw)
  local keys, fa, fb = {}, {}, {}
  for _, one in ipairs{ { a, fa }, { b, fb } } do
    for _, f in ipairs(one[1].facts or {}) do
      if not fa[f[1]] and not fb[f[1]] then keys[#keys + 1] = f[1] end
      one[2][f[1]] = f[2]
    end
  end
  for _, k in ipairs(keys) do beside(k, fa[k], fb[k], a, b, x, maxw) end
  para("Only what the sources state is shown. Most instruments’ full ranges aren’t " ..
       "in this encyclopaedia.", F.SMALL, C.faint, x, maxw)
  gap(20)
end

-- Every other instrument, by family, to put beside `en`.
local function layout_pick(en, x, maxw)
  para("Compare " .. short(en) .. " With", F.TITLE, C.title, x, maxw)
  gap(4)
  para("Pick an instrument, or type both in the box: “oboe vs clarinet”.",
       F.BODY, C.dim, x, maxw)
  for _, fam in ipairs{ "Strings", "Woodwind", "Brass", "Percussion", "Plucked" } do
    local list = {}
    for _, other in ipairs(ENTRIES) do
      if other.kind == "instrument" and other.family == fam and other ~= en then
        list[#list + 1] = { label = short(other), id = other.id,
                            action = function() compare(en, other) end }
      end
    end
    if #list > 0 then
      header(fam, maxw, x)
      chips(list, x, maxw)
    end
  end
  gap(16)
end

local function layout(w)
  rows = {}
  local PAD = S(20)
  -- A reading column of about a hundred characters, centred in a wide window
  -- (Apple's Layout page: restrict the width of text for readability). It is
  -- measured in the body font, so it grows with Text Size. A hundred rather
  -- than the typographer's seventy: seventy narrows the default window's page
  -- too, and its closed index then no longer fits without scrolling (ADR 0010).
  gfx.setfont(F.BODY)
  local col = textw("Doublings and pairings that the standard literature agrees on, " ..
                    "each one with the page of its source.")
  local maxw = math.min(w - PAD * 2, col)
  if maxw < S(120) then maxw = S(120) end
  local x = math.max(PAD, math.floor((w - maxw) / 2))
  COL_R = x + maxw

  if st.view == "index" then
    para("Orchestration Helper", F.TITLE, C.title, x, maxw)
    gap(2)
    para("Type an instrument, a section, a composer — or a mood — in the box " ..
         "above: “trombone”, “string section”, “cor anglais”, “Bernard " ..
         "Herrmann”, “Bach”, “mysterious”. You get the doublings and pairings " ..
         "that the standard literature agrees on. Everything is stored locally; " ..
         "nothing is ever fetched from the internet.",
         F.BODY, C.dim, x, maxw)
    gap(6)
    para("Or click a family below to open it. Press F1 to see the keyboard shortcuts.",
         F.SMALL, C.faint, x, maxw)

    layout_saved("Favourites", "favourites", x, maxw)
    layout_saved("Recent", "recent", x, maxw)
    if rows[#rows].t == "chips" then gap(10) end

    local fams, order = {}, {}
    for _, en in ipairs(ENTRIES) do
      local f = en.family or "Other"
      if not fams[f] then fams[f] = {}; order[#order + 1] = f end
      local list = fams[f]
      list[#list + 1] = en
    end
    local rank = { Strings = 1, Woodwind = 2, Brass = 3, Percussion = 4,
                   Plucked = 5, Voices = 6, Combining = 7, Craft = 8,
                   Character = 9, Reference = 10,
                   Composers = 11, ["Film Composers"] = 12 }
    table.sort(order, function(a, b)
      return (rank[a] or 50) < (rank[b] or 50)
    end)
    local nopen = 0
    for _, f in ipairs(order) do
      local on = st.open[f] and true or false
      if on then nopen = nopen + 1 end
      fold(f, #fams[f], on, maxw, x)
      if on then
        local list = {}
        table.sort(fams[f], function(a, b) return a.name < b.name end)
        for _, en in ipairs(fams[f]) do
          list[#list + 1] = { label = en.name, id = en.id }
        end
        gap(2)
        chips(list, x, maxw)
        gap(4)
      end
    end
    gap(10)
    rule(6)
    para(("%d entries in %d families. %s · To see the sources, click Sources at the top.")
         :format(#ENTRIES, #order,
                 nopen == #order and (KEYNAME.ctrlleft .. " closes them all.")
                                 or (KEYNAME.ctrlright .. " opens them all.")),
         F.SMALL, C.faint, x, maxw)
    gap(16)

  elseif st.view == "noresult" then
    para("Nothing Found for “" .. st.query .. "”", F.TITLE, C.title, x, maxw)
    gap(4)
    para("Try a plainer word — “horn”, “strings”, “timpani”, “Mozart”, " ..
         "“menacing” — or clear the box with Esc to see the whole index. Spelling " ..
         "is forgiving, but the encyclopaedia only covers the orchestra, the " ..
         "composers who wrote for it, and the craft of scoring for it.",
         F.BODY, C.dim, x, maxw)
    gap(16)

  elseif st.view == "help" then
    para("How to Use It", F.TITLE, C.title, x, maxw)
    gap(6)
    local keys = {
      { "Type", "Search as you type; the best match is shown straight away." },
      { "oboe vs clarinet", "Compare two instruments: how they combine, which is " ..
        "stronger, and their registers. Compare With… on an instrument’s page " ..
        "does the same." },
      { KEYNAME.updown, "Move through the other matches." },
      { KEYNAME.enter, "Keep the highlighted match and close the list of matches." },
      { "Esc", "Clear the box; press it again to go to the index." },
      { KEYNAME.leftright, "Move the cursor; " .. KEYNAME.del .. " and " ..
        KEYNAME.fwddel .. " edit." },
      { KEYNAME.favourite, "Add the page to Favourites, or remove it. Favourites, " ..
        "and the last few pages you stopped at, are listed on the index." },
      { KEYNAME.altleft, "Go back to the previous entry." },
      { "Scroll wheel, Page Up, Page Down", "Scroll." },
      { "F1", "Show this page." },
      { "Tab " .. KEYNAME.backtab, "Move a white ring between the buttons, families " ..
        "and names; " .. KEYNAME.enter .. " or Space presses the one ringed." },
      { KEYNAME.bigger .. " " .. KEYNAME.smaller, "Make the text bigger or smaller, " ..
        "up to twice the size; " .. KEYNAME.actual .. " goes back to 100%. Options " ..
        "at the top does the same, and it is remembered." },
      { "Click a name", "Open that entry." },
      { "Click a family", "On the index, open or close it; what you leave " ..
        "open is remembered." },
      { KEYNAME.ctrlright .. " " .. KEYNAME.ctrlleft,
        "On the index, open or close every family." },
    }
    for _, k in ipairs(keys) do
      gfx.setfont(F.LABEL)
      local kw = S(150)
      row{ t = "text", s = k[1], f = F.LABEL, c = C.title, x = x, h = gfx.texth + S(3) }
      para(k[2], F.BODY, C.text, x + kw, maxw - kw)
      gap(2)
    end
    header("What’s in Here", maxw, x)
    para("Doublings and pairings in unison, in octaves, in thirds and sixths, and " ..
         "in harmony; section rosters and how they divide; relative strengths for " ..
         "balancing a doubling; and the blend bridges between the groups.",
         F.BODY, C.text, x, maxw)
    gap(8)
    para("Composers too, concert and film. Each composer entry answers one working " ..
         "question: if you want this sound, what did they actually put together? " ..
         "And because those entries name the instruments a composer is known for, " ..
         "every instrument page lists the composers worth studying for it.",
         F.BODY, C.text, x, maxw)
    gap(8)
    para("It also works backwards. Type a mood — “mysterious”, “menacing”, " ..
         "“triumphant” — and you get the orchestral resources that produce it. " ..
         "Those entries come from Belkin’s character glossary; read his caveats on " ..
         "the Character page before leaning on them, because used as a recipe book " ..
         "they turn into clichés.", F.BODY, C.text, x, maxw)
    gap(8)
    para("Rare combinations are deliberately kept out of the suggestion lists. " ..
         "Where a source explicitly warns against something, or calls it rare, it " ..
         "appears under “Use sparingly” instead — so the advice stays honest " ..
         "without recommending what nobody writes.", F.BODY, C.text, x, maxw)
    header("Citations", maxw, x)
    para("Every item is tagged with the work it comes from, and with the page or " ..
         "chapter where that work was read in full. “Pending” after a tag means the " ..
         "claim came from a summary of the source and hasn’t been checked against " ..
         "the full text. The tags are spelled out on the Sources page.", F.BODY, C.text, x, maxw)
    gap(16)

  elseif st.view == "sources" then
    para("Sources", F.TITLE, C.title, x, maxw)
    gap(4)
    para("Every item in this encyclopaedia is tagged with one or more of the works " ..
         "below. Works read in full are cited by page, chapter or title where they " ..
         "have one; those marked Pending haven’t been read in full yet.", F.BODY, C.dim, x, maxw)
    local order = { "RK", "BERL", "SIN", "WP", "BEL", "HUG", "IDIO", "ACTOR",
                    "OMT", "MOD", "FILM" }
    for _, tag in ipairs(order) do
      local s = SOURCES[tag]
      if s then
        header(s.tag .. " — " .. s.short, maxw, x)
        para(s.full, F.BODY, C.text, x, maxw)
        if s.pending then
          gap(4)
          para("Pending: gathered from summaries, not yet checked against the full text.",
               F.LABEL, C.title, x, maxw)
        end
      end
    end
    header("A Note on the Reading", maxw, x)
    para("Rimsky-Korsakov and Singleton are quoted directly and cited by page. " ..
         "Berlioz, Lavignac, Gevaert, Stone and Forsyth appear as Singleton quotes " ..
         "them, and are named in the text where that is the case. The present-day " ..
         "references were consulted to check that the historical advice still holds " ..
         "and to supply modern section sizes. Those marked Pending are cited by tag " ..
         "alone, because only summaries of them were read.",
         F.BODY, C.text, x, maxw)
    gap(16)

  elseif st.view == "compare" then
    layout_compare(st.entry, st.other, x, maxw)

  elseif st.view == "pick" then
    layout_pick(st.entry, x, maxw)

  elseif st.view == "entry" and st.entry then
    local en = st.entry
    para(en.name, F.TITLE, C.title, x, maxw)
    gfx.setfont(F.SMALL)
    row{ t = "text", s = ((en.family or "") .. "  ·  " .. (en.kind or "")):upper(),
         f = F.SMALL, c = C.faint, x = x, h = gfx.texth + S(8) }
    local actions = { favourite_chip() }
    if en.kind == "instrument" then
      table.insert(actions, 1, { label = "Compare With…", id = "compare",
                                 action = function() go("pick", en, true) end })
    end
    chips(actions, x, maxw)
    -- found by its text, not its name: say where, or the match looks arbitrary
    local hit = st.query ~= "" and st.why and st.why[en.id]
    if hit then
      local s = "Found in the introduction below."
      if hit.item then
        s = "Found under “" .. hit.where .. "”: " .. hit.item
      elseif hit.where then
        s = "Found under “" .. hit.where .. "”."
      end
      para(s, F.SMALL, C.dim, x, maxw)
      gap(6)
    end
    if en.summary then
      para(en.summary, F.BODY, C.text, x, maxw)
    end
    if en.facts and #en.facts > 0 then
      gap(10)
      local kw = math.min(S(170), math.floor(maxw * 0.34))
      for _, f in ipairs(en.facts) do
        gfx.setfont(F.SMALL)
        local klines = wrap(f[1]:upper(), kw - S(12))
        gfx.setfont(F.SUB)
        local lh = gfx.texth + S(3)
        local vlines = wrap(f[2], maxw - kw)
        for i = 1, math.max(#klines, #vlines) do
          row{ t = "kv", key = klines[i], val = vlines[i],
               keyx = x, valx = x + kw, h = lh }
        end
        gap(5)
      end
    end

    for _, sec in ipairs(en.sec or {}) do
      header(sec[1], maxw, x)
      items(sec[2], x, maxw)
    end

    if en.composers and #en.composers > 0 then
      header("Composers noted for it", maxw, x)
      local list = {}
      local seen = {}
      for _, id in ipairs(en.composers) do
        local c = BY_ID[id]
        if c and not seen[id] then
          seen[id] = true
          list[#list + 1] = { label = c.name, id = id }
        end
      end
      chips(list, x, maxw)
    end

    if en.related and #en.related > 0 then
      header("See also", maxw, x)
      local list = {}
      for _, id in ipairs(en.related) do
        local r = BY_ID[id]
        if r then list[#list + 1] = { label = r.name, id = r.id } end
      end
      chips(list, x, maxw)
    end
    gap(20)
  end

  -- resolve y positions
  local y = 0
  for _, r in ipairs(rows) do
    r.y = y
    y = y + (r.h or 0)
  end
  st.rows = rows
  st.content_h = y
end

------------------------------------------------------------------------------
-- DRAW
------------------------------------------------------------------------------

-- gfx.mouse_cap is a bitfield. Test it arithmetically so the script runs on
-- every Lua version REAPER has shipped.
local function cap(bit)
  return (gfx.mouse_cap % (bit * 2)) >= bit
end
local function inrect(x, y, w, h)
  return gfx.mouse_x >= x and gfx.mouse_x <= x + w
     and gfx.mouse_y >= y and gfx.mouse_y <= y + h
end
local function hot(x, y, w, h, action)
  st.hot[#st.hot + 1] = { x = x, y = y, w = w, h = h, action = action }
end

-- The ring Tab draws round a control: near-white, two pixels, outside it.
-- Not the accent - yellow means switched on, and a ringed control need not be.
local function ring(key, x, y, w, h)
  if st.focus ~= key then return end
  setcol(C.title)
  local t = math.max(2, S(2))
  for i = 1, t do
    gfx.rect(x - S(1) - i, y - S(1) - i, w + 2 * (S(1) + i), h + 2 * (S(1) + i), 0)
  end
end

-- The Options menu: Text Size, Theme and Fades. gfx.showmenu opens at gfx.x,
-- gfx.y and is modal; the click that chose an item can come back once it
-- closes, so clicks are ignored for a quarter of a second after (ScaleView for
-- REAPER learned this).
local function options_menu(b)
  local items = {}
  for i, p in ipairs(TEXT_SIZES) do
    items[i] = (i == TEXTSIZE and "!" or "") .. (i == #TEXT_SIZES and "<" or "") .. p .. "%"
  end
  gfx.x, gfx.y = b.x, b.y + b.h
  local pick = gfx.showmenu(">Text Size|" .. table.concat(items, "|") .. (Look and Look.items() or ""))
  st.menu_closed = reaper.time_precise()
  if not pick or pick <= 0 then return end
  if pick <= #TEXT_SIZES then set_text_size(pick)
  elseif Look and Look.took(pick, #TEXT_SIZES + 1) then reaper.SetExtState(EXT, "look", Look.text(), true) end
end

-- The disclosure triangle on a fold row: right-pointing when closed, down when
-- open. gfx.triangle is confirmed present in the REAPER API reference
-- ("Draws a filled triangle, or any convex polygon"), so it is used directly.
-- An earlier version stacked gfx.rect because the reference had not been seen
-- and the call could not be verified; that caution is no longer needed.
-- (cx, cy) is the marker's centre; the colour is whatever is already set.
local function marker(cx, cy, down)
  local long, short = S(9), S(6)
  local hl, hs = long / 2, short / 2
  if down then
    gfx.triangle(cx - hl, cy - hs, cx + hl, cy - hs, cx, cy + hs)
  else
    gfx.triangle(cx - hs, cy - hl, cx - hs, cy + hl, cx + hs, cy)
  end
end

-- Work out the whole top strip - header bar, search box, match chips - and
-- return its geometry. Nothing is drawn yet: the body needs to know how tall
-- this is, and the body is drawn first so that the strip can paint over it.
local function top_geometry()
  local w = gfx.w
  local g = { pad = S(20) }

  -- header buttons, right to left, 28 points tall and 12 apart
  gfx.setfont(F.SUB)
  g.btn_h = math.max(S(28), gfx.texth + S(8))
  g.header_h = g.btn_h + S(16)
  local by, top_by = S(8), S(8)
  local specs = {
    { "b:sources", "Sources", st.view == "sources",
      function() go("sources", nil, true) end },
    { "b:index", "Index", st.view == "index", function()
        st.query, st.caret, st.sugg, st.sel = "", 0, {}, 1
        go("index", nil, true)
      end },
    { "b:help", "Help", st.view == "help", function() go("help", nil, true) end },
    { "b:size", "Options", false, options_menu },
  }
  -- Back is named in words, not drawn as a bare "<" that would need a tooltip.
  local backw = math.max(textw("Back") + S(24), g.btn_h)
  local leftmost = S(8) + backw + S(12)
  g.buttons = {}
  local rx, inrow = w - S(8), 0
  g.title_right = nil
  for _, sp in ipairs(specs) do
    local bw = textw(sp[2]) + S(24)
    -- a narrow window (or large text) puts the rest on a row of their own,
    -- so no button is ever drawn over another (Apple's Layout: nothing
    -- becomes unreachable as the window narrows)
    if rx - bw < leftmost and inrow > 0 then
      g.title_right = g.title_right or rx
      by = by + g.btn_h + S(12)
      rx, inrow = w - S(8), 0
    end
    rx = rx - bw
    table.insert(g.buttons, 1, { key = sp[1], label = sp[2], on = sp[3],
      fn = sp[4], x = rx, y = by, w = bw, h = g.btn_h })
    rx = rx - S(12)
    inrow = inrow + 1
  end
  g.title_right = g.title_right or rx
  table.insert(g.buttons, 1, { key = "b:back", label = "Back", on = false,
    fn = back, x = S(8), y = top_by, w = backw, h = g.btn_h })
  for _, b in ipairs(g.buttons) do
    b.action = function() b.fn(b) end
  end
  g.header_h = by + g.btn_h + S(8)
  table.sort(g.buttons, function(a, b)       -- Tab goes in reading order
    if a.y ~= b.y then return a.y < b.y end
    return a.x < b.x
  end)

  gfx.setfont(F.INPUT)
  g.search_h = gfx.texth + S(14)
  g.search_y = g.header_h + S(10)
  g.search_x = g.pad
  g.search_w = w - g.pad * 2

  local y = g.search_y + g.search_h + S(10)

  -- match chips, laid out over at most two rows
  g.chips = {}
  g.more = nil
  if #st.sugg >= 2 then
    gfx.setfont(F.SMALL)
    local morew = textw(("+%d more"):format(#st.sugg)) + S(12)
    gfx.setfont(F.SUB)
    local ch = math.max(S(28), gfx.texth + S(8))
    local x0, maxw = g.pad, w - g.pad * 2
    local cx, line, drawn = x0, 1, 0
    for i, en in ipairs(st.sugg) do
      local cw = textw(en.name) + S(24)
      -- on the last row, leave room for "+N more" so it stays in the window
      local function fits()
        local room = (line >= 2 and i < #st.sugg) and morew or 0
        return cx + cw + room <= x0 + maxw
      end
      if not fits() and drawn > 0 then
        if line == 1 then
          line = 2
          cx = x0
          y = y + ch + S(12)
        end
        if not fits() then
          g.more = { s = ("+%d more"):format(#st.sugg - drawn), x = cx, y = y }
          break
        end
      end
      g.chips[#g.chips + 1] =
        { label = en.name, x = cx, y = y, w = cw, h = ch, i = i, entry = en,
          key = "m:" .. en.id, action = function()
            st.sel = i
            st.view, st.entry, st.scroll, st.dirty = "entry", en, 0, true
          end }
      cx = cx + cw + S(12)
      drawn = drawn + 1
    end
    y = y + ch + S(12)
  end

  g.top_h = y

  -- the footer wraps rather than running off the window's edge
  gfx.setfont(F.SMALL)
  g.footer_lines = wrap(st.view == "index"
    and ("Click a family to open it · " .. KEYNAME.ctrlright .. " opens all · " ..
         KEYNAME.ctrlleft .. " closes all · F1 for help · Works offline")
     or (KEYNAME.updown .. " matches · " .. KEYNAME.enter .. " opens · " ..
         "Esc clears · " .. KEYNAME.altleft .. " goes back · F1 for help · " ..
         "Works offline"), w - S(40))
  g.footer_lh = gfx.texth + S(2)
  g.footer_h = #g.footer_lines * g.footer_lh + S(6)
  return g
end

-- Header buttons are the one place this window has real controls, so they take
-- the scheme's control greys - which sit lighter than the ground, and therefore
-- force dark text on every one of them, not just the chosen one. `on` marks the
-- current view, and that is what the accent is for.
local function button(b)
  local label, bx, by, bw, bh, on = b.label, b.x, b.y, b.w, b.h, b.on
  local over = inrect(bx, by, bw, bh)
  local down = over and cap(1)
  if on then
    setcol(C.accent)
  else
    setcol(down and C.control_a or (over and C.control_h or C.control))
  end
  gfx.rect(bx, by, bw, bh, 1)
  setcol(C.ink)
  gfx.setfont(F.SUB)
  gfx.x, gfx.y = bx, by + math.floor((bh - gfx.texth) / 2)
  gfx.drawstr(label, 1, bx + bw, by + bh)
  ring(b.key, bx, by, bw, bh)
  hot(bx, by, bw, bh, b.action)
end

local function draw_top(g)
  local w = gfx.w

  -- opaque backdrop, so body text scrolled up here is covered
  setcol(C.bg)
  gfx.rect(0, 0, w, g.top_h, 1)

  -- header bar
  setcol(C.panel)
  gfx.rect(0, 0, w, g.header_h, 1)
  setcol(C.line)
  gfx.rect(0, g.header_h - 1, w, 1, 1)

  for _, b in ipairs(g.buttons) do button(b) end

  -- the name, between Back and the buttons, if there is room for it
  local backb = g.buttons[1]
  gfx.setfont(F.HEAD)
  setcol(C.dim)
  local tx0 = backb.x + backb.w + S(12)
  local name = "ORCHESTRATION HELPER"
  if textw(name) <= g.title_right - tx0 then
    gfx.x, gfx.y = tx0, backb.y + math.floor((g.btn_h - gfx.texth) / 2)
    gfx.drawstr(name, 0, g.title_right, backb.y + g.btn_h)
  end

  -- search box
  local sx, sy, sw, sh = g.search_x, g.search_y, g.search_w, g.search_h
  setcol(inrect(sx, sy, sw, sh) and C.panel2 or C.sunken)
  gfx.rect(sx, sy, sw, sh, 1)
  setcol(C.edge)                        -- an input's edge, 3:1 or more
  gfx.rect(sx, sy, sw, sh, 0)

  gfx.setfont(F.INPUT)
  local tx = sx + S(12)
  local ty = sy + math.floor((sh - gfx.texth) / 2)
  if st.query == "" then
    setcol(C.faint)
    gfx.x, gfx.y = tx, ty
    -- never cut short: the long hint where it fits, else the plain word
    local hint = "Search for an instrument, section, composer or mood"
    if textw(hint) > sw - S(112) then hint = "Search" end
    gfx.drawstr(hint, 0, sx + sw - S(100), sy + sh)
  else
    setcol(C.text)
    gfx.x, gfx.y = tx, ty
    gfx.drawstr(st.query, 0, sx + sw - S(100), sy + sh)
  end

  st.blink = st.blink + 1
  if (st.blink % 64) < 40 then
    local cx = tx + textw(st.query:sub(1, st.caret))
    setcol(C.accent)
    gfx.rect(cx, ty, math.max(1, S(1)), gfx.texth, 1)
  end

  if #st.sugg > 0 then
    gfx.setfont(F.SMALL)
    setcol(C.faint)
    local s = (#st.sugg == 1) and "1 match" or (#st.sugg .. " matches")
    gfx.x = sx + sw - S(12) - textw(s)
    gfx.y = sy + math.floor((sh - gfx.texth) / 2)
    gfx.drawstr(s)
  end
  hot(sx, sy, sw, sh, function() st.caret = #st.query end)

  -- match chips
  gfx.setfont(F.SUB)
  for _, c in ipairs(g.chips) do
    local sel = (c.i == st.sel)
    local over = inrect(c.x, c.y, c.w, c.h)
    -- the chosen match is the state that is on, so it alone takes the accent -
    -- filled, which means dark ink on it
    setcol(sel and C.accent or (over and C.frame_hover or C.sunken))
    gfx.rect(c.x, c.y, c.w, c.h, 1)
    if not sel then
      setcol(C.edge)
      gfx.rect(c.x, c.y, c.w, c.h, 0)
    end
    setcol(sel and C.ink or (over and C.title or C.text))
    gfx.x, gfx.y = c.x, c.y + math.floor((c.h - gfx.texth) / 2)
    gfx.drawstr(c.label, 1, c.x + c.w, c.y + c.h)
    ring(c.key, c.x, c.y, c.w, c.h)
    hot(c.x, c.y, c.w, c.h, c.action)
  end
  if g.more then
    setcol(C.faint)
    gfx.setfont(F.SMALL)
    gfx.x, gfx.y = g.more.x, g.more.y + S(4)
    gfx.drawstr(g.more.s)
  end
end

local function draw_body(top, bottom)
  local w = gfx.w
  local viewh = bottom - top
  if viewh < S(40) then return end

  if st.dirty or st.laidout_w ~= w then
    layout(w)
    st.laidout_w = w
    st.dirty = false
  end

  st.maxscroll = math.max(0, st.content_h - viewh + S(10))
  if st.scroll > st.maxscroll then st.scroll = st.maxscroll end
  if st.scroll < 0 then st.scroll = 0 end

  for _, r in ipairs(st.rows) do
    local y = top + r.y - st.scroll
    local rh = r.h or 0
    if y + rh >= -S(40) and y <= bottom + S(40) then
      if r.t == "text" then
        gfx.setfont(r.f)
        setcol(r.c)
        gfx.x, gfx.y = r.x, y
        gfx.drawstr(r.s, 256)
        if r.cite then
          gfx.setfont(F.SMALL)
          setcol(C.faint)
          gfx.x, gfx.y = r.right - textw(r.cite), y + S(3)
          gfx.drawstr(r.cite, 256)
        end
      elseif r.t == "kv" then
        if r.key then
          gfx.setfont(F.SMALL)
          setcol(C.faint)
          gfx.x, gfx.y = r.keyx, y + S(2)
          gfx.drawstr(r.key, 256)
        end
        if r.val then
          gfx.setfont(F.SUB)
          setcol(C.text)
          gfx.x, gfx.y = r.valx, y
          gfx.drawstr(r.val, 256)
        end
      elseif r.t == "pair" then
        gfx.setfont(r.f)
        for _, one in ipairs{ { r.a, r.ax, r.ac }, { r.b, r.bx, r.bc } } do
          if one[1] then
            setcol(one[3])
            gfx.x, gfx.y = one[2], y
            gfx.drawstr(one[1], 256)
          end
        end
      elseif r.t == "hrule" then
        setcol(r.c, r.a or 1)
        gfx.rect(r.x, y + S(2), r.w, 1, 1)
      elseif r.t == "rule" then
        setcol(C.line)
        gfx.rect(S(20), y + math.floor(rh / 2), w - S(40), 1, 1)
      elseif r.t == "fold" then
        local visible = (y >= top and y + rh <= bottom)
        local over = visible and inrect(r.x, y, r.w, rh)
        if over then
          setcol(C.frame_hover)
          gfx.rect(r.x, y, r.w, rh, 1)
        end
        setcol(r.on and C.title or C.dim)
        marker(r.x + S(5), y + math.floor(rh / 2), r.on)
        gfx.setfont(F.HEAD)
        setcol(over and C.title or C.head)
        gfx.x, gfx.y = r.x + S(18), y + math.floor((rh - gfx.texth) / 2)
        gfx.drawstr(r.name:upper(), 256)
        ring("f:" .. r.name, r.x, y, r.w, rh)
        gfx.setfont(F.SMALL)
        setcol(C.faint)
        local cn = tostring(r.n)
        gfx.x = r.x + r.w - textw(cn)
        gfx.y = y + math.floor((rh - gfx.texth) / 2)
        gfx.drawstr(cn, 256)
        setcol(C.line)
        gfx.rect(r.x, y + rh - 1, r.w, 1, 1)
        if visible then
          hot(r.x, y, r.w, rh, function() toggle_family(r.name) end)
        end
      elseif r.t == "chips" then
        gfx.setfont(F.SUB)
        for _, c in ipairs(r.items) do
          local visible = (y >= top and y + c.h <= bottom)
          local over = visible and inrect(c.x, y, c.w, c.h)
          setcol(over and C.frame_hover or C.sunken)
          gfx.rect(c.x, y, c.w, c.h, 1)
          setcol(C.edge)                -- its fill alone is 1.1:1 on the ground
          gfx.rect(c.x, y, c.w, c.h, 0)
          setcol(over and C.title or C.text)
          gfx.x, gfx.y = c.x, y + math.floor((c.h - gfx.texth) / 2)
          gfx.drawstr(c.label, 1, c.x + c.w, y + c.h)
          ring(c.key, c.x, y, c.w, c.h)
          if visible then
            hot(c.x, y, c.w, c.h, c.action)
          end
        end
      end
    end
  end

  if st.maxscroll > 0 then
    local tx = w - S(6)
    setcol(C.sunken)
    gfx.rect(tx, top, S(4), viewh, 1)
    local knobh = math.max(S(30),
      math.floor(viewh * (viewh / (st.content_h + S(10)))))
    local knoby = top + math.floor((viewh - knobh) * (st.scroll / st.maxscroll))
    setcol(C.grab)
    gfx.rect(tx, knoby, S(4), knobh, 1)
  end
end

-- Everything Tab can reach, in reading order: the header's buttons, the
-- matches, then the page's families and names. Body items keep their place on
-- the page (y), so one scrolled out of sight can be brought into view.
local function build_focus(g)
  local list = {}
  for _, b in ipairs(g.buttons) do
    list[#list + 1] = { key = b.key, action = b.action }
  end
  for _, c in ipairs(g.chips) do
    list[#list + 1] = { key = c.key, action = c.action }
  end
  for _, r in ipairs(st.rows) do
    if r.t == "fold" then
      local name = r.name
      list[#list + 1] = { key = "f:" .. name, y = r.y, h = r.h,
                          action = function() toggle_family(name) end }
    elseif r.t == "chips" then
      for _, c in ipairs(r.items) do
        list[#list + 1] = { key = c.key, y = r.y, h = c.h, action = c.action }
      end
    end
  end
  st.focusables = list
  st.view_top, st.view_bottom = g.top_h, gfx.h - g.footer_h
end

local function focused()
  for i, f in ipairs(st.focusables) do
    if f.key == st.focus then return f, i end
  end
end

local function move_focus(back_wards)
  local L = st.focusables
  if #L == 0 then return end
  local _, cur = focused()
  local n
  if back_wards then
    n = (not cur or cur <= 1) and #L or cur - 1
  else
    n = cur and (cur % #L + 1) or 1
  end
  local f = L[n]
  st.focus = f.key
  -- bring a page item into view
  if f.y and st.view_top then
    local viewh = st.view_bottom - st.view_top
    if f.y < st.scroll then
      st.scroll = math.max(0, f.y - S(12))
    elseif f.y + f.h > st.scroll + viewh then
      st.scroll = f.y + f.h - viewh + S(12)
    end
  end
end

local function draw_footer(g)
  local y = gfx.h - g.footer_h
  setcol(C.panel)
  gfx.rect(0, y, gfx.w, g.footer_h, 1)
  setcol(C.line)
  gfx.rect(0, y, gfx.w, 1, 1)
  setcol(C.faint)
  gfx.setfont(F.SMALL)
  for i, ln in ipairs(g.footer_lines) do
    gfx.x, gfx.y = S(20), y + S(4) + (i - 1) * g.footer_lh
    gfx.drawstr(ln, 256)
  end
end

------------------------------------------------------------------------------
-- INPUT
------------------------------------------------------------------------------

-- REAPER returns the named keys as multi-byte values; pack the names to match.
local function K(s)
  local v = 0
  for i = 1, #s do v = v * 256 + s:byte(i) end
  return v
end
local KEY = {
  up = K("up"), down = K("down"), left = K("left"), right = K("rght"),
  pgup = K("pgup"), pgdn = K("pgdn"), home = K("home"), fin = K("end"),
  del = K("del"), f1 = K("f1"),
}

-- A character past ASCII arrives as 'u' in the top byte over its code point.
local UNICODE = 0x75000000

local mouse_was_down = false

local function handle_mouse()
  local down = cap(1)
  local settled = reaper.time_precise() - st.menu_closed > 0.25
  if down and not mouse_was_down and settled then
    st.focus = nil
    -- last hotspot registered is the topmost one, so walk backwards
    for i = #st.hot, 1, -1 do
      local hs = st.hot[i]
      if inrect(hs.x, hs.y, hs.w, hs.h) then
        hs.action()
        break
      end
    end
  end
  mouse_was_down = down

  if gfx.mouse_wheel ~= 0 then
    st.scroll = st.scroll - (gfx.mouse_wheel / 120) * S(64)
    gfx.mouse_wheel = 0
  end
end

local function clear_query()
  st.query, st.caret, st.sugg, st.sel = "", 0, {}, 1
end

-- The caret counts bytes; these step it over a whole character.
local function char_before(i)
  repeat i = i - 1 until i <= 0 or not st.query:find("^[\x80-\xBF]", i + 1)
  return math.max(0, i)
end
local function char_after(i)
  repeat i = i + 1 until i >= #st.query or not st.query:find("^[\x80-\xBF]", i + 1)
  return math.min(#st.query, i)
end

local function insert(s)
  st.query = st.query:sub(1, st.caret) .. s .. st.query:sub(st.caret + 1)
  st.caret = st.caret + #s
  requery()
end

-- Returns false once the window has been closed.
local function handle_keys()
  while true do
    local c = gfx.getchar()
    if c == -1 then return false end
    if c == 0 then return true end

    local ctrl = cap(4)
    local alt  = cap(16)
    local f = st.focus and focused()

    if ctrl and (c == 61 or c == 43) then              -- Ctrl/Cmd + = (or +)
      set_text_size(TEXTSIZE + 1)
    elseif ctrl and c == 45 then                       -- Ctrl/Cmd + -
      set_text_size(TEXTSIZE - 1)
    elseif ctrl and c == 48 then                       -- Ctrl/Cmd + 0
      set_text_size(1)
    elseif ctrl and c == 4 then                        -- Ctrl/Cmd + D
      toggle_favourite()
    elseif c == 9 then                                 -- Tab, Shift+Tab
      move_focus(cap(8))
    elseif f and (c == 13 or c == 32) then             -- press the ringed one
      f.action()
    elseif c == 27 and st.focus then                   -- Esc: drop the ring first
      st.focus = nil
    elseif c == 27 then                                -- Esc
      if st.query ~= "" then
        clear_query()
        requery()
      else
        clear_query()
        go("index", nil, false)
      end
    elseif c == 13 then                                -- Enter
      if #st.sugg > 0 then
        local en = st.sugg[st.sel]
        st.sugg, st.sel = { en }, 1
        st.view, st.entry, st.scroll, st.dirty = "entry", en, 0, true
      end
    elseif c == 8 then                                 -- Backspace
      if st.caret > 0 then
        local from = char_before(st.caret)
        st.query = st.query:sub(1, from) .. st.query:sub(st.caret + 1)
        st.caret = from
        requery()
      end
    elseif c == KEY.del then
      if st.caret < #st.query then
        st.query = st.query:sub(1, st.caret) .. st.query:sub(char_after(st.caret) + 1)
        requery()
      end
    elseif c == KEY.left then
      if alt then back()
      elseif ctrl and st.view == "index" then set_all_families(false)
      elseif st.caret > 0 then st.caret = char_before(st.caret) end
    elseif c == KEY.right then
      if ctrl and st.view == "index" then set_all_families(true)
      elseif st.caret < #st.query then st.caret = char_after(st.caret) end
    elseif c == KEY.home then
      if ctrl then st.scroll = 0 else st.caret = 0 end
    elseif c == KEY.fin then
      if ctrl then st.scroll = math.huge else st.caret = #st.query end
    elseif c == KEY.up then
      if #st.sugg > 1 then
        st.sel = (st.sel - 2) % #st.sugg + 1
        st.view, st.entry, st.scroll, st.dirty = "entry", st.sugg[st.sel], 0, true
      else
        st.scroll = st.scroll - S(48)
      end
    elseif c == KEY.down then
      if #st.sugg > 1 then
        st.sel = st.sel % #st.sugg + 1
        st.view, st.entry, st.scroll, st.dirty = "entry", st.sugg[st.sel], 0, true
      else
        st.scroll = st.scroll + S(48)
      end
    elseif c == KEY.pgup then
      st.scroll = st.scroll - math.max(S(80), gfx.h - S(160))
    elseif c == KEY.pgdn then
      st.scroll = st.scroll + math.max(S(80), gfx.h - S(160))
    elseif c == KEY.f1 then
      go("help", nil, true)
    elseif c >= 32 and c <= 126 then
      st.focus = nil                                   -- typing goes to the box
      insert(string.char(c))
    elseif (c >= 160 and c <= 255) or (c >= UNICODE + 160 and c <= UNICODE + 0x10FFFF) then
      st.focus = nil
      insert(utf8.char(c >= UNICODE and c - UNICODE or c))
    end
  end
end

------------------------------------------------------------------------------
-- WINDOW
------------------------------------------------------------------------------

local function num(s, dflt)
  return tonumber(s) or dflt
end

load_text_size()
if Look then Look.read(reaper.GetExtState(EXT, "look")) end
-- The smallest window that opens grows with the text size, so the header's
-- buttons and a few lines of the page always fit when it first appears.
local grow = TEXT_SIZES[TEXTSIZE] / 100
local win_w = math.max(math.floor(460 * grow), num(reaper.GetExtState(EXT, "w"), 760))
local win_h = math.max(math.floor(360 * grow), num(reaper.GetExtState(EXT, "h"), 680))
local win_x = num(reaper.GetExtState(EXT, "x"), 150)
local win_y = num(reaper.GetExtState(EXT, "y"), 110)
local win_d = num(reaper.GetExtState(EXT, "dock"), 0)

load_open()
load_saved()

gfx.ext_retina = 1
gfx.init("Orchestration Helper", win_w, win_h, win_d, win_x, win_y)
if gfx.ext_retina and gfx.ext_retina > 1 then RETINA = gfx.ext_retina end
rescale()

reaper.atexit(function()
  local d, wx, wy, ww, wh = gfx.dock(-1, 0, 0, 0, 0)
  reaper.SetExtState(EXT, "dock", tostring(d or 0), true)
  if ww and ww > 100 and wh and wh > 100 then
    reaper.SetExtState(EXT, "w", tostring(math.floor(ww)), true)
    reaper.SetExtState(EXT, "h", tostring(math.floor(wh)), true)
    reaper.SetExtState(EXT, "x", tostring(math.floor(wx)), true)
    reaper.SetExtState(EXT, "y", tostring(math.floor(wy)), true)
  end
  gfx.quit()
end)

requery()

local last_retina = gfx.ext_retina

-- The window's title says what is open (gfx.init with a name alone retitles an
-- open window), so the Window menu and the Dock name the page, not just the app.
local shown_title = "Orchestration Helper"
local function retitle()
  local t = "Orchestration Helper"
  if st.view == "entry" and st.entry then t = t .. " — " .. st.entry.name
  elseif st.view == "compare" then
    t = t .. " — " .. short(st.entry) .. " and " .. short(st.other)
  elseif st.view == "pick" then t = t .. " — Compare " .. short(st.entry)
  elseif st.view == "help" then t = t .. " — Help"
  elseif st.view == "sources" then t = t .. " — Sources" end
  if t ~= shown_title then
    shown_title = t
    gfx.init(t)
  end
end

local function loop()
  if not handle_keys() then return end

  -- follow the window between displays of different pixel density
  if gfx.ext_retina and gfx.ext_retina ~= last_retina then
    last_retina = gfx.ext_retina
    RETINA = (gfx.ext_retina > 1) and gfx.ext_retina or 1
    rescale()
    st.dirty = true
  end

  local bg = shown(C.bg)
  gfx.clear = math.floor(bg[1] * 255 + 0.5)
            + math.floor(bg[2] * 255 + 0.5) * 256
            + math.floor(bg[3] * 255 + 0.5) * 65536
  if Look then Look.gfxBegin() end

  st.hot = {}
  local g = top_geometry()
  -- body first, then the opaque header strip and footer paint over it
  draw_body(g.top_h, gfx.h - g.footer_h)
  draw_top(g)
  draw_footer(g)
  build_focus(g)
  retitle()
  note_recent()
  if Look then Look.gfxEnd() end

  handle_mouse()
  gfx.update()
  reaper.defer(loop)
end

loop()
