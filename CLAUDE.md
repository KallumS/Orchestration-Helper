# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A ReaScript (Lua) for REAPER: an offline orchestration encyclopaedia. The user
types an instrument, section or composer and gets doublings, pairings and
combinations, each item citing its source. Two data files hold the content; one
script renders them.

Read `README.md` for the user-facing description and the source bibliography.
Read `docs/SESSION-LOG.md` for why things are the way they are — decisions,
rejected alternatives, and the bugs already found and fixed.
Read `COLOUR.md` before touching a colour: the scheme is shared with another
project, and its least obvious rule is the easiest to break.
Read `MUSIC-THEORY.md` for the theory the data files are instances of — the
principles, the disagreements between sources, and the wider harmony, counterpoint
and form vocabulary those sources assume.
Read `docs/adr/` **before changing anything structural or editorial.** Nineteen
decision records, one per choice that would be expensive to reverse or that someone
would otherwise undo by accident because the reason is not visible in the code. Each
says what it cost and what it rules out. The session log is the narrative; an ADR
answers only *why is it like this*.

If you make a decision of that kind, add a record rather than only a commit message:
`docs/adr/README.md` has the format, and the index table at the bottom of it needs the
new row. A decision reversible in an afternoon with no consequences does not need one.

## Commands

The script has no build step and no linter (the Mac app has one, below).

```bash
tests/all.sh                      # everything, in parallel (LUA=path if lua5.4 isn't on PATH)
lua5.4 tests/run.lua              # the main suite (281 checks); exits non-zero on failure
lua5.4 tests/run.lua search       # one part: rest, search, compare, saved, 760x680, 470x380, 1400x900
lua5.4 tests/audit-aliases.lua    # report search keys claimed by >1 entry
lua5.4 tests/audit-sources.lua    # citation coverage per source tag
luac5.4 -p 'Orchestration Helper.lua'   # syntax check without running
luac5.4 -p orchestration_data.lua
macos/build.sh                    # the Mac app, on a Mac (CI does this: .github/workflows/macos-app.yml)
```

The Mac app (ADR 0015) runs this same script: `macos/host.c` implements the
`gfx`/`reaper` calls it uses around an embedded Lua, `macos/mac.m` draws them.
**A new `gfx` or `reaper` call in the script needs a function in `host.c`**
(and `backend.h`, `mac.m`, `sim.c` if it draws), or the app stops with an
error. To run the core on Linux: build `macos/sim.c` as the workflow's `test`
job does, then `sim "$PWD/Orchestration Helper.lua" 8 trombone "" @close ""`.

A fresh container has no Lua: `apt-get install -y lua5.4`.

Below a part there is no filter. To run one scenario, drive the harness
directly — this is the normal way to investigate behaviour without REAPER:

```lua
dofile("tests/harness.lua")
_H.type("trombone")          -- types the string, then ends the frame
_H.press(_H.K("pgdn"), 4)    -- one keypress per frame, 4 frames
local drawn = _H.run(30)     -- run up to 30 frames, return every drawstr
print(table.concat(drawn, " | "))
```

`tests/harness.lua` is a headless stand-in for the `gfx` and `reaper` APIs.
Helpers it provides: `_H.type`, `_H.press`, `_H.keys`, `_H.raw`, `_H.frame`,
`_H.run`, `_H.drawn`, `_H.clear_drawn`, `_H.frameno`, `_H.setsize`,
`_H.mouse(x,y,capbits)`, `_H.wheel`, `_H.K`, `_H.datapath`, `_H.composerspath`,
`_H.placed` (each string with its pen position, colour and width), `_H.find`,
`_H.rects`, `_H.extstate`, `_H.menupick` / `_H.menu`, `_H.title` (the window's
title) and `_H.systemfonts` / `_H.faces` (the faces "the system has", the first
standing in for any other as an OS does, and the face each font slot got).
`_H.onframe` is not provided but *called if you assign it* — a per-frame hook, the
way to inject a click or resize partway through a run. A `false` in the key queue
is a frame boundary, which is what `_H.type` and `_H.press` append; without it
every queued key is consumed in a single frame.

`_H.find("STRINGS")` returns the pen position of the last `drawstr` of exactly
that string, which is how a test clicks something. `gfx.rect` draws nothing in
the harness but is recorded (`_H.rects()`: position, fill and the colour set),
which is how the Tab ring, the chosen bar and the control sizes are checked;
`_H.placed()` carries the colour of each string too. `gfx.showmenu` answers
`_H.menupick` once and records the menu in `_H.menu`; `reaper.time_precise` is a
clock that moves a thirtieth of a second a frame; `_H.extstate()` is the saved
settings. **Each `_H.run` starts the script afresh** (the ExtState survives), so
a test that presses Tab queues `_H.frame()` first: Tab needs a drawn frame to
know what it can reach. Park the pointer off the window afterwards
(`_H.mouse(-100, -100, 0)`) or the next frame keeps the hover state.

**The harness approximates font metrics** (character count × size factor). It
verifies structure and behaviour, never appearance. Nothing in this repo has been
run inside REAPER. ADR 0012 records why the harness exists, the two design choices
that carry its value, and the ways it has itself been wrong.

When adding a check, **verify it fails** by deliberately breaking what it guards.
A check that passes on first write may be passing vacuously; both citation checks
were confirmed this way.

## Architecture

### Data drives layout (ADR 0002)

`layout()` walks the entry's `sec` list and emits rows generically. Adding
entries, sections or items requires **no code changes**. Only these need code:

- a new top-level *family* → add it to the `rank` table inside `layout()`, or it
  sorts to the end of the index. Current order: Strings, Woodwind, Brass,
  Percussion, Plucked, Voices, Combining, Craft, Character, Reference, Composers,
  Film Composers.
- a new *source tag* → add it to the `order` array in the `sources` view, or it
  will not appear on the Sources page
- a section title containing the substring `"sparingly"` is coloured as a warning
  (`header()` checks for it) — a semantic dependency on the string

### The index folds (ADR 0010)

The index emits one `fold` row per family and the family's chips only when it is
open. `st.open` maps family name —> `true`; everything else follows from that.

- **Closed is the default.** A first run shows the search box over twelve family
  bands, nothing else. That is the point of the feature, and `tests/run.lua`
  checks it, along with the fact that the closed index fits without scrolling.
- **The open set is persisted** as a tab-separated list of family *names* under
  `ExtState` key `open`, not as a bitmask over the `rank` order. A family added
  later therefore starts closed rather than inheriting a neighbour's saved bit.
- **The whole band is the click target**, not the words: the `fold` row is
  `maxw` wide and registers one hotspot across it.
- **Ctrl+Right / Ctrl+Left** open and close every family. There is no free
  single-key shortcut — every printable character 32—126 goes into the search
  box — so the modifier is not decoration.
- **The disclosure triangle uses `gfx.triangle`**, in `marker()`. The API
  reference confirms it: "Draws a filled triangle, or any convex polygon." It was
  first written as stacked `gfx.rect` calls because the reference had not been
  seen and the call could not be verified; that caution is recorded in the session
  log and is no longer needed.
- A row is only hoverable when it is **wholly inside the viewport**
  (`y >= top and y + h <= bottom`). The body is drawn before the opaque top
  strip and footer, so without that gate a row scrolled underneath either would
  light up under a pointer nowhere near it.

### Frame pipeline (order matters)

```
top_geometry()   -- measures the header/search/match strip, draws nothing
draw_body(top, bottom)
draw_top(g)      -- opaque; paints over body content scrolled above `top`
draw_footer(g)   -- opaque; paints over body content below `bottom`
handle_mouse()
```

The body is drawn **first** so the opaque top strip and footer clip it. Do not
reorder these (ADR 0008). An earlier version drew the header first and tried to
mask with a small rect, which left scrolled text colliding with the search box;
another version mutated `gfx.h` to fake a viewport, which is not supported.

### Two-stage layout

`layout(w)` builds `st.rows`, a flat list of primitive typed rows (`text`, `kv`,
`chips`, `rule`, `hrule`, `gap`) each with an absolute `y`. `draw_body` draws only
rows inside the viewport. Relayout happens when `st.dirty` is set or the window
width changes — both checked at the top of `draw_body`.

### Scroll clamping lives in exactly one place (ADR 0009)

`draw_body` clamps `st.scroll` against `st.maxscroll`. Key handlers and the wheel
set **unclamped** targets (`st.scroll = math.huge` for Ctrl+End). This is
deliberate: `maxscroll` is only known after a layout, so a keypress arriving in
the same frame as a view change would otherwise be clamped against a stale value
and silently do nothing.

### Search ranking

(ADR 0017.) `KEYS` is a flat list of `{key, words, entry, pen}` built at load from
each entry's name, id, aliases and family. Lower score wins; ties break
alphabetically. The tiers are listed above `search()`: names (exact 0, prefix 10,
query-starts-with-key 24, contains 30, all words 34), then the entries' text
(heading 50, label 52, fact or summary 54, detail 56), then the middle of a name,
then typos, then half-typed words in the text.

- **The text is read before a typo is guessed at**, and only when the query names
  nothing. Otherwise "mute" is a misspelt flute. The exception: a name one typo
  away wins when the words as typed appear nowhere in the text ("bels").
- `pen` is added to every tier. Family keys carry `pen = 25` so typing `strings`
  lands on String Section rather than whichever instrument of that family sorts
  first. Removing it reintroduces a real bug (see the session log).
- `passages()` stems every heading, item, fact and summary once, on the first
  search that needs it. Do not rebuild it per keystroke.
- `SYNONYMS` holds translations and abbreviations only ("con sordino"). A word
  that merely *suggests* another is an editorial claim and needs a cited entry.
- A match found in the text says where (`st.why`, "Found under …").

**Accents**: `fold`/`foldw` drop them, so an alias needs no accented twin. The
query is UTF-8 and `st.caret` counts bytes: step it with `char_before` and
`char_after`, never by one.

### Reverse links

Composer entries carry `instruments = {ids}`. At load the script inverts this
into `target.composers`, which renders as the "Composers noted for it" chip row
on instrument pages. Write the association once, in the composer entry.

### Comparing (ADR 0018)

"oboe vs clarinet", or **Compare With…** on an instrument's page. Views `pick` and
`compare` (`st.entry`, `st.other`); `st.history` holds `{id}` or `{id, id}`.
Everything shown is an existing cited item, a fact, or the `ratio` sum. A label
abbreviation the matcher doesn't know goes in `NAMES`.

### Favourites and recent (ADR 0019)

`saved.favourites` and `saved.recent` hold page keys (`page_key()`: an id, or a
sorted `id/id`), each stored in `ExtState` under its own name. `note_recent()` runs
every frame and records a page after `RECENT_AFTER` seconds. **Entry ids are in
people's settings now: don't rename one.** Unknown ids are kept, not shown.

### Two databases, merged at load (ADR 0003)

`orchestration_data.lua` (instruments, sections, cross-group topics) and
`orchestration_composers.lua` (composers) each return `{ENTRIES, SOURCES}`. The
script loads the first and requires it, then loads the second inside `pcall` and
merges — the composers file is optional and its absence is not an error. Entry
ids must be unique **across both files**.

### REAPER compatibility constraints (ADR 0001)

- **`gfx` only.** No ReaImGui, SWS or js_ReaScriptAPI, so a stock install runs
  it. The API reference has 59 `gfx.` entries and **zero** matches for `ImGui`,
  so this is a property of the API, not a preference.
- **`gfx` functions available but unused**, worth knowing before writing a
  workaround: `triangle` (filled convex polygon), `roundrect`, `arc`, `circle`,
  `gradrect`, `muladdrect`, `blurto`, `setcursor`, `showmenu` (a real popup menu),
  `loadimg`/`blit`, `getdropfile`, `clienttoscreen`.
- **`drawstr` flags**, since the script passes them as bare numbers: `1` centre
  horizontally, `2` right justify, `4` centre vertically, `8` bottom justify,
  `256` ignore the right/bottom arguments (otherwise the text is clipped to them).
  The common `drawstr(s, 256)` in this script means "no clipping".
- **Ctrl on Windows is Command on macOS.** `gfx.mouse_cap` bit 4 is "Control
  (Windows) or Command (macOS)"; bit 32 is the Windows key, or Control on macOS.
  So the index's Ctrl+Left/Right are Cmd+Left/Right on a Mac. `gfx.getchar` also
  returns Ctrl/Cmd+A..Z as 1..26, below the 32..126 range the search box accepts,
  so they cannot reach the query by accident.
- **No bitwise operators.** `gfx.mouse_cap` is tested arithmetically via
  `cap(bit)` so the script runs on every Lua version REAPER has shipped.
- **No clipboard.** Not in the core API (`CF_SetClipboard` is SWS).
- Named keys arrive as packed multi-byte integers; `K("pgdn")` builds them from
  the string rather than hard-coding magic numbers.
- Hotspots are rebuilt into `st.hot` every frame and iterated **backwards** on
  click, so the topmost (last-drawn) target wins.
- **No widget library, so every state is drawn by hand.** `inrect()` is tested at
  draw time and the fill chosen there; `button()` reads `cap(1)` itself for the
  held state. There is no style stack to push.

### Words on screen (ADR 0013)

The window's own text follows Apple's writing guidelines (after Noterator's
0053): title-style buttons and page titles (**Help**, **Index**, **Sources**,
"How to Use It"), sentence-case help, hints and footer, em dashes and curly
quotes, "cursor" not "caret", and keys named through `KEYNAME` - the Mac's
symbols (⌘→, ⌥←) when `GetOS` says macOS, words elsewhere. Section headings,
fact keys and item labels in the data take the same typography; summaries,
details and quoted sources are content and stay as written. Search folds
punctuation away, so a curly apostrophe changes no match. The harness's
`GetOS` returns "Other", so tests see the words; the Mac test sets it.

### Apple's HIG Foundations (ADR 0014)

After Transient Shuffler and the ReaImGui family's 0009, drawn by hand because
this is `gfx` (`docs/apple-hig-review.md` is the page-by-page review):

- **Every line of text 7:1 on the ground.** `dim` `#BAC0C9`, `faint` `#B0B6C0`,
  `warn_text` `#FF9E96` for a warning's words (the red `warn` is for its rule
  only). A new text colour must clear 7:1; the suite checks every string drawn.
- **Text Size** 100/125/150/200%: `TEXTSIZE` indexes `TEXT_SIZES`, and
  `rescale()` sets `SCALE = RETINA * size` and remakes the fonts. Everything is
  measured through `S()`, so **every new size goes through `S()`** or it will not
  grow. Ctrl/Cmd with `=` `-` `0` in `handle_keys`, and the **Options** button's
  `gfx.showmenu`. Saved as a percentage under `textsize`.
- **Controls 28 tall, 12 apart**: header buttons (laid out in `top_geometry`,
  `g.buttons`), match chips and name chips. Their labels are `F.SUB` (13).
- **Tab / Shift+Tab** move `st.focus` (a key: `b:help`, `m:<id>`, `f:<family>`,
  `c:<row>:<id>`) through `st.focusables`, which `build_focus` rebuilds after
  each frame in reading order; `ring(key, ...)` draws it where the control is
  drawn. A new clickable thing gets a key, a `ring` call and a place in
  `build_focus`, or Tab cannot reach it. Return or Space presses; Esc and typing
  drop the ring; a click clears it.
- **A chosen control** gets the accent, with no bar under it (ADR 0016).
- **Clicks wait 0.25 s after the menu closes** (`st.menu_closed`): a modal
  menu's click can come back late.

The final sweep (16 October, ADR 0014's dated section) added, and new code keeps:

- **The system face**, picked once by `pick_font()` after `gfx.init` and kept
  only if `gfx.getfont()` says it was given; the old face otherwise.
- **Shapes 3:1.** A chip or a field has an `edge` outline (`#6D7581`, 3.2:1); a
  fill of `sunken` alone is 1.1:1 and shows nothing. The scrollbar's grab is 3:1
  on its track.
- **Nothing past the window's edge at 200%**: rows of buttons wrap (the header
  takes a second row), lines of text wrap (the footer), a hint too long for its
  box is replaced by a shorter one, never clipped. The suite checks every string
  on three pages at 200% in a 460-point window.
- **The page is a centred reading column** of about a hundred body characters
  (`layout()`, `COL_R` for the citations' right edge). Narrower costs ADR 0010's
  closed index fitting the default window.
- **Buttons say what they do in words** (`Back`, not `<`): a `gfx` window has no
  tooltips to name a symbol.
- **The title names the page** (`retitle()`, `gfx.init(name)` alone).

### Colour (ADR 0011)

`C` is keyed by role, not by shade, and built with `hex(0xRRGGBB)`. The scheme is
shared with another project and documented in `COLOUR.md`; read it before
changing a value. The two rules that break quietly:

- **R < G < B in every grey.** A neutral grey at the same lightness looks correct
  in a diff and only reads as flat on screen beside the yellow. The suite checks
  the bias, exempting `accent` and `warn`.
- **The accent is spent only on what is switched on** — the current view's
  button, the selected match chip, the caret. Three uses, and the suite fails if
  it grows past four or if a second accent appears. Item labels and section
  headers were amber and blue before the scheme landed; they come off the ramp
  now, so hierarchy rests on weight, size and lightness.
- **Light controls force dark text.** `control` is far lighter than the ground, so
  every header button takes `ink` — the unchosen ones too. Same for the selected
  match chip, which is filled with the accent.

## Data schema

```lua
e{ id="trombone", name="Trombone", family="Brass", kind="instrument",
   aliases={"trombones","tbn","posaune"},      -- include misspellings people type
   summary="...",                               -- ≥40 chars; the suite checks
   facts={ {"Notes","Non-transposing"} },       -- key/value rows
   sec={                                        -- ordered; renders in this order
     {"Pairings in unison", {
        {"3 Trombones","Extreme power and resonance.","RK p.55"},  -- label, detail, citation
     }},
   },
   instruments={"strings","harp"},              -- composers only; drives reverse links
   related={"tuba","horn"},                     -- clickable "See also"
   ratio=4,                                     -- balance ratio, only where IDIO gives one
}
```

`kind` is free text used only for the subtitle line, which renders as
`FAMILY · KIND` — so do not repeat the family in it. Values in use: `instrument`,
`section`, `topic`, `technique`, `composer`, `mood`.

Invariants the suite enforces: unique ids across both files; `name`, `family`,
`kind` and a substantial `summary` present; **every item cited**; every citation
naming a tag declared in some `SOURCES` table; **every `BEL`, `IDIO`, `HUG`, `BERL`
and `ACTOR` citation carrying a locator** (a page, a chapter or a page title), since
all five have been read in full and a bare tag would be an un-upgraded citation
rather than an honest limit; no `BERL`-only item quoting at length (rule 6); every
declared source cited somewhere; no source missing from the Sources page `order`
array; every `related` and `instruments` id resolving.

**Alias collisions** are allowed where both entries are a fair answer (`drums` →
Percussion Section and Timpani; `basses` → Double Bass and Chorus), since the
user can arrow through the matches. They are *not* allowed where a dedicated
entry exists: when the `dynamics` entry was added, the word had to be removed
from `balance`'s aliases or the alphabetical tie-break sent it to the wrong page.
`tests/audit-aliases.lua` reports them:

```bash
lua5.4 tests/audit-aliases.lua      # currently: basses, drums, plucked
```

It must dedupe keys *within* an entry before comparing across entries — an entry
whose name, id and one alias all fold to the same key would otherwise look like a
three-way collision with itself, and the report becomes useless. (A one-liner in
this file did exactly that until it was run and replaced with the script.)

## Editorial rules

These are project conventions, not preferences. Breaking them corrupts what the
tool is for. Rules 2, 3, 4 and 6 have decision records — ADRs 0004, 0006, 0005 and
0007 — which give the reasoning and the cost; this list is the working summary.

1. **Cite everything.** Every item's third element is a source tag. The suite
   fails on uncited items. If you cannot cite it, do not add it.
2. **Consensus only.** Anything a source calls rare, seldom used, exceptional or
   not recommended is **never** listed as a suggestion. It goes under a
   "Use sparingly" section with the source's own wording. The point is to explain
   why not to do something without recommending what nobody writes.
3. **Disagreement is content.** Where the historical treatises and present-day
   teaching conflict, give both and say so. Two worked examples: oboe + clarinet in
   unison (Rimsky-Korsakov scores it freely, much present-day teaching warns against
   it), and **doubling the violins in octaves** — Rimsky-Korsakov recommends
   Vns I / Vns II at the octave `RK p.40`, while Berlioz says that unless the passage
   lies high the unison is far better `BERL The violin`. Both are on the `violin`
   page, next to each other, with the register as the deciding factor. Finding a
   disagreement like this is a *result*, not a problem to resolve away.
4. **Cite at the precision the evidence supports.** This is per-source, and it
   changes when better evidence arrives.
   - `RK`, `BEL` — cited **by page**. `BEL` began as tag-only and was
     upgraded when the author's own 65-page PDF of *Artistic Orchestration* was
     supplied; every existing BEL claim was re-verified against it, one was found
     unsupported and rewritten, and the suite now **fails on a bare `BEL`**
     without a page.
   - `WP` — a web article with no pagination, so cited by tag. Its 48 citations
     carry no page (45 bare `WP`, 3 paired with another tag), and that is
     correct, not a gap; this file claimed `WP` was cited by page until they were
     counted. It supplies the instrumentation shorthand and the bibliography, and
     is the least authoritative source here — prefer `RK` or `BEL` wherever both
     cover a claim.
   - `SIN` — page numbers are *approximations* anchored to the volume's
     illustration list, because the Gutenberg transcription has no page breaks.
     Use `SIN ch.VIII` where no anchor exists.
   - `IDIO`, `HUG`, `ACTOR`, `BERL` — cited by **chapter, page title or instrument**.
     None of the four is paginated, but each names its pages, which is enough to
     find a claim. Two things worth knowing about how they got here:
     - `IDIO` began as tag-only. When the full text arrived every existing claim was
       re-checked and **all fourteen were confirmed**, so the citations were upgraded
       rather than rewritten — the opposite outcome to the `BEL` round, and worth
       remembering as the other possibility. `HUG` and `ACTOR` were split out of the
       `MOD` umbrella on the same principle, once each had been read in full.
     - `BERL` carries the extra constraint in rule 6: the treatise is public domain
       but the translation consulted is not, so those items paraphrase.
   - `OMT`, `MOD`, `FILM` — gathered from search-result summaries rather than full
     page reads, so cited by tag only. **These are the incomplete sources**, and
     between them they carry 136 of the 1,520 items: `FILM` 77, `MOD` 58, `OMT` 1.
     If a full text for any of them arrives, do what was done for `BEL` and
     `IDIO`: re-verify every claim against it first, then upgrade. Note that a
     full *Open Music Theory* was supplied and did **not** contain its
     orchestration chapter, so `OMT` is still un-upgradable.

   Their `SOURCES` records carry `pending = true`, which marks them on the Sources
   page and adds "· Pending" to any item resting on nothing else. Remove the flag
   only when the full text has been read and the claims re-verified.

   `tests/audit-sources.lua` prints the coverage, which is the fastest way to see
   where the evidence is thin. It separates `WP` from the rest: Wikipedia *was*
   read in full and simply has no pages, so its 48 tag-only citations are a
   property of the source, not a gap. Regenerate the table rather than trusting a
   remembered number — a first pass at this counted `SIN ch.VIII` as a source
   called `VIII` and reported `SIN` one item high.

   ```bash
   lua5.4 tests/audit-sources.lua
   ```
5. **Quote intermediaries honestly.** Lavignac, Gevaert, Stone and Forsyth appear
   *as Singleton quotes them*, and are named as such in the text. Berlioz now
   appears both ways: quoted through Singleton (`SIN`), and cited directly from his
   own treatise (`BERL`).
6. **Mind whose words they are, separately from whose ideas.** Berlioz's treatise
   is public domain; the modern English translation consulted for `BERL` is not,
   and reserves all rights. So **`BERL` items state Berlioz's substance in this
   encyclopaedia's own words** rather than reproducing the translator's sentences.
   Facts and ideas are free; a translator's prose is their work. Where Berlioz is
   quoted word for word in this repo it is from the older public-domain translation
   Singleton uses, and the item carries `SIN` as well as `BERL`. The suite enforces
   this: a `BERL`-only item with a quoted run over twelve words fails. The same
   discipline applies to any future source that is a copyrighted translation or
   edition of an old text — cite it, use it, do not copy out of it.
7. **Leave gaps rather than guess.** Composers with no citable orchestration
   specifics were omitted and are listed as omitted inside the app, under
   "Composers: How to Use Them".

## Environment notes

- Direct page fetching (`WebFetch`, `curl`) is blocked by the network egress
  proxy. `WebSearch` works and returns substantive summaries — that is how all
  present-day material was gathered, and why it is cited by tag.
- The reference documents that seeded the database were session uploads and are
  **not in the repo**: two public-domain treatises, the Wikipedia orchestration
  article, the REAPER API reference, a zip of Alan Belkin's materials (seven chapter
  pages plus `bk-O-O.pdf`, the 65-page *Artistic Orchestration*), and later the
  generated REAPER API function reference plus full-site zips of *The Idiomatic
  Orchestra*, Hugill's *The Orchestra: A User's Manual* and *Open Music Theory*.
  See `docs/SESSION-LOG.md` for what each contained. **None of them can be assumed
  present.** If a claim needs re-verifying, ask for the source again rather than
  guessing; that is how the one unresolved `MOD` citation on the String Section page
  came to be left open.
- **`WebSearch` works, `WebFetch` and `curl` do not** — but the useful lesson from the
  later rounds is that a supplied full text beats both, and that the difference is
  visible in the citations: a search summary can only ever earn a bare tag.
- Extracting a PDF here needs a workaround: `poppler-utils` will not install
  (404 from the archive) and `pypdf` crashes on import because the system
  `cryptography` wheel panics under pyo3. Blocking it first works:
  `for n in ("cryptography","cryptography.exceptions","Crypto"): sys.modules[n]=None`
  then `from pypdf import PdfReader`.
- When probing rendered output in the harness, remember it records one entry per
  *wrapped line*, so a phrase spanning a line break will not be found by a
  substring search, and section headers are drawn upper-cased. Cap the output of
  any dump: accumulating 70 frames of a long page prints thousands of lines.

## Themes and fades

The window is drawn in one of twenty themes, chosen in Options → Theme (0016),
and what a click changes fades. `orchestration_look.lua` holds both.
`M.set(theme)` and `M.turn(0xRRGGBB)` are the themes: colours stay written in
the house scheme and are turned as they're used, so **every new colour goes
through `turn`**. `KT_HOST` set by the host (Kalibre) means it does both
itself. The code is the same in the whole family: change it everywhere or
nowhere.

## The Ableton device (branch `ableton`)

`ableton/` is Orchestration Helper as a Max for Live MIDI effect, for Live 12.1 or later (it runs on Max 9's JavaScript, in a `[v8ui]`). It is on this branch only: `ableton` is `main` with the device added, so REAPER work goes on `main` and is merged in (`git merge main`). `ableton/README.md` is the musician's guide to it.

- **Build**: `python3 ableton/kit/build.py ableton/device.json` writes the `.amxd`, the `.maxpat` and the bundle `OrchestrationHelper.js`; with `--check` it fails if they are stale. Rebuild after any change to the code it carries, the kit or `device.json`, and commit what it writes: the user copies those files straight into Live.
- **Test**: `node --test ableton/tests/test_device.js`, on a pretend Max and a pretend Live set (`ableton/kit/test/max.js`).
- **Picture**: `node ableton/window.js` redraws `ableton/window.png` ("trom" typed into the search), the picture in both READMEs, from the device's own drawing code on that pretend Max; it needs Playwright's Chromium. Redraw it after any change to what the device shows, and look at it.
- **The kit is shared.** `ableton/kit/` is the same in all eighteen family repositories with a device: change it in one, copy it to all, rebuild and test each. `ableton/kit/runtime/` is Middaw's `runtime/`, copied unchanged - fix Middaw, then copy. `ableton/kit/VENDORED.md` has the commits.
- **Not yet opened in Live.** Everything is tested against stand-ins for Max and the Live Object Model; say so rather than claim it works in Live.
- **The device runs `Orchestration Helper.lua` and its two data files unchanged** on Middaw's Lua, with REAPER's `gfx` and `reaper` tables supplied by `ableton/kit/lua_device.js`. Same rule as the Mac app's `host.c`: **a new `gfx` or `reaper` call in the script needs a function there too** (in every kit), or the device stops with an error.
- **`orchestration_look.lua` is left out of `device.json` on purpose** (0020): the colours are Live's, so the device has no themes or fades.
- Keys reach the script only while the device's window has focus, through Max's `[key]`.
- **The colours are Live's**: `ableton/kit/palette.js`, after Ableton Live 8's default theme (Starting Blocks' experiment of 18 September 2026, commit 2765b0a3): neutral greys, an amber accent, every word 7:1, ink on every button. `Palette.tone` translates the script's colours as the window draws: the house scheme's one for one, its yellow to the amber, any other grey made neutral at the same brightness, other colours left alone. So nothing in the script changes for Live, and a new house colour in it needs a line in `HOUSE`. `kit/test/palette_suite.js` (run by `tests/test_device.js`) holds the contrast. The REAPER version keeps the house scheme.
