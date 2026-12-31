# Session log — building Orchestration Helper

A record of how this repository came to exist, what was decided and why, what
went wrong on the way, and what is still unverified. Written for whoever picks it
up next, including future Claude sessions.

Begun 19 September 2026 from an empty repository containing only a LICENSE. Eight
rounds so far, each triggered by the user either asking for something or supplying
source material:

| — | Date | What happened |
| --- | --- | --- |
| §1–6 | 19 Sep | The brief, the database, composer entries, the first `CLAUDE.md` and this log |
| §6a | 19 Sep | Belkin's *Artistic Orchestration*: craft topics, character glossary, `BEL` upgraded to page citations |
| §6b | 19 Sep | Documentation verified against the repo; collapsible index; the shared colour scheme |
| §6c | 19 Sep | The Idiomatic Orchestra, Hugill, Open Music Theory, the REAPER API reference; `MUSIC-THEORY.md` |
| §6d | 22 Sep | Berlioz cited directly; ACTOR split out of `MOD`; editorial rule 6 |
| §6e | 23 Sep | Twelve architecture decision records; documentation audit |

---

## 1. The brief

The user asked for a ReaScript that helps with orchestration decisions: a simple
text box where typing an instrument or section name returns suggested pairings and
doublings. Stated requirements:

- Typing `trombone` → the most common doublings and pairings for it.
- Typing `string section` → the instruments most commonly used in string sections.
- **All information stored locally. No internet connection at any point.**
- Draw on reputable sources for doublings, pairings, and section membership.
- **General consensus only** — "if there is a rare pairing of two instruments,
  that info should be ignored and not incorporated into the script."
- Think of it as an encyclopaedia that saves the user searching the internet.

Two follow-ups arrived mid-turn during the first build:

1. "Could you examine the entirety of the uploaded documents for useful info
   rather than just sections please" — so the reading was widened from the
   combination chapters to the whole of both books.
2. "Please don't rely only on the documents I provided — information will be
   available on the web for you to use too" — so present-day references were
   brought in to corroborate and update the historical advice.

A third request in a later turn added composer entries: "if a user types 'Bernard
Hermann' it'll show his favourite doublings, or 'Johann Sebastian Bach' it'll give
info on his favourite instruments", classical and film both.

---

## 2. Source material

### Session uploads (not in the repo)

Four documents were attached to the session. They are the origin of the database
but were never committed — they are large, and two are copyrighted web pages.

| File | What it is | Size |
| --- | --- | --- |
| `bc618f8e-pg33900.txt` | Rimsky-Korsakov, *Principles of Orchestration*, ed. Steinberg, trans. Agate (1922). Project Gutenberg #33900. Public domain. | 317 KB / 7,594 lines |
| `c6432308-pg73991.txt` | Esther Singleton, *The Orchestra and Its Instruments* (1917). Project Gutenberg #73991. Public domain. | 539 KB / 11,105 lines |
| `e62941a7-Orchestration_-_Wikipedia.html` | Wikipedia, "Orchestration". CC BY-SA. | 339 KB |
| `4c3edd4b-REAPER_API_functions.html` | REAPER ReaScript API reference. | 958 KB / 7,471 lines |

**Both books were read in full**, not sampled. Rimsky-Korsakov is the single most
valuable source: chapters II and III are almost entirely explicit doubling and
combination tables, and chapter I gives section rosters and balance ratios.
Singleton supplies instrument character (quoting Berlioz and Lavignac at length),
seating, historical rosters, and a per-composer "contribution to the orchestra"
summary for most major figures. The Wikipedia page supplied the instrumentation
shorthand and per-composer score analyses (Bach, Rameau, Haydn, Mozart, Beethoven,
Berlioz, Wagner, Mahler, Debussy).

Techniques used to mine them, worth repeating if the sources are re-attached:

- `grep -n` on the table of contents to locate chapters, then read sequentially.
- For composers, a Python script split both books into paragraphs and kept only
  those mentioning a composer **and** an orchestration keyword, then deduplicated.
  That reduced 850 KB to a 120 KB digest of high-signal paragraphs.
- Singleton has a per-composer rhetorical device — "What did X do for the
  Orchestra?" / "X's gift to the Orchestra was…" — which a targeted regex found.

### Web research

Requested by the user in follow-up 2. **Direct page fetching is blocked** in this
environment by the network egress proxy (`WebFetch` and `curl` both return
`EGRESS_BLOCKED` for every external domain; `curl "$HTTPS_PROXY/__agentproxy/status"`
confirms the policy). `WebSearch` works, because it routes through the Anthropic
API rather than the proxy, and returns substantive summaries.

Consequence, recorded honestly in the README and CLAUDE.md: everything from the
web is **cited by tag, not by page**, and phrased no more precisely than a search
summary supports.

Material gathered this way:

- **Present-day practice** (`MOD`, `BEL`, `OMT`, `IDIO`) — modern section sizes
  (14/12/10/8/6 common, 16-18/16/12/12/8 full-scale, "add 2 per smaller
  section"); Belkin's "planes of tone" and his rule against unnecessary unison
  doubling; the standard blended pairs (low clarinet + viola, horn + cello, oboes
  + trumpets at soft dynamics, bassoons + string pizzicato); within-family
  doubling preference and the cello/bass alliance; the horn 1-3-high / 2-4-low
  convention; that two identical instruments in unison risk intonation trouble
  while three or more become a chorus.
- **Film composers** (`FILM`) — specific ensembles and techniques for thirteen
  composers. The richest finds: Herrmann's bespoke ensembles (strings-only
  *Psycho*, nine harps and five organs, twelve flutes and nine trombones with no
  strings in *Torn Curtain*), Goldsmith's extended techniques (horns without
  mouthpieces, echoplex, shofar and serpent in *Alien*), Desplat's twelve flutes
  as an entire woodwind section, Shore's culture-per-instrument scheme.

---

## 3. Key decisions

Most of these now also have a decision record in `docs/adr/`, which gives the
consequences and says how (or whether) the codebase defends the decision. This
section is the contemporaneous account — what was decided at the time and on what
evidence. Where the two differ, the ADR is current and this is history.

### `gfx`, not ReaImGui (ADR 0001)

Checked the REAPER API reference: **243 matches for the string `gfx.`, which is 59
distinct functions, and zero matches for `ImGui`.** Both numbers appear in the
documentation and they measure different things — worth knowing, because they look
like a contradiction. ReaImGui is a third-party extension. Since the brief demanded the tool
just work, the GUI uses the built-in `gfx` API. Also confirmed there is no
clipboard function in the core API, so no copy feature was attempted.

### Data separate from code, and data-driven layout

The renderer walks a generic `sec` list of `{label, detail, citation}` items.
Adding content never touches the script. This was the single most useful decision:
the composer database was added later with only five small patches to the script
(load and merge, reverse links, family rank, one chip row, one source-tag list).

### Two data files

Composers went in `orchestration_composers.lua` rather than swelling the main file
past 4,700 lines. The script requires the first and `pcall`s the second, so the
composers file is optional and its absence is not an error.

### Reverse links instead of duplicated data

Composer entries declare `instruments = {ids}`; the script inverts that at load
into `target.composers` and renders a "Composers noted for it" row on instrument
pages. The association is written once. The alternative — editing 33 instrument
entries to name composers — would have duplicated it and drifted.

### The consensus rule

The user's requirement needed a mechanism, not just good intentions. Rule adopted:
anything a source calls rare, seldom used, exceptional or not recommended is
**never** in a suggestion list; it goes under a "Use sparingly" section with the
source's own wording. So bassoon + oboe in unison is not offered as a pairing
(Rimsky-Korsakov: "very seldom found except in certain orchestral tutti") but is
recorded as a caution on both instruments' pages.

Rationale: silently deleting it would lose genuinely useful information — the user
wants to know *why not*. Presenting it as a suggestion would violate the brief.
The third option satisfies both.

Where sources genuinely disagree, both are given. Oboe + clarinet in unison is the
worked example: Rimsky-Korsakov recommends it, much modern teaching warns against
it, and Schubert's *Unfinished* and Tchaikovsky use it freely.

### Citation precision

Different sources get different precision, stated openly:

- `RK`, `WP` — by page.
- `SIN` — **approximate** pages. The Gutenberg transcription has no page breaks,
  so numbers were interpolated from the volume's own illustration list (which
  gives a facing page per plate) plus the chapter ranges in its contents table.
  Where no anchor exists — most of chapter VIII — the citation reads `SIN ch.VIII`
  rather than inventing a number. This caveat was added after noticing that some
  early cites were interpolated more confidently than the evidence justified.
- `BEL`, `OMT`, `IDIO`, `MOD`, `FILM` — by tag only, because of the fetch block.

Berlioz, Lavignac, Gevaert, Stone and Forsyth are quoted *as Singleton quotes
them* and named as such — not cited as if consulted directly.

### Leaving gaps

Searches returned no orchestration specifics for Rota, Delerue, Elmer Bernstein,
Jarre, Horner, Thomas Newman, Sibelius, Copland, Britten, Bartók and others. They
were omitted and are **listed as omitted** inside the app, under "Composers: How
to Use Them", with the reason. Better an honest gap than a confident guess.

---

## 4. Bugs found and fixed during development

All found by the headless harness, none by inspection alone. Recorded because
several are easy to reintroduce.

1. **`break` not ending its block.** `if not words:find(w) then all = false break end`
   — accepted by Lua 5.4 but fragile. Restructured.

2. **Mutating `gfx.h` to fake a viewport.** The first draft set `gfx.h = saveh - fh`
   around `draw_body`. `gfx.w`/`gfx.h` are framebuffer dimensions and writing them
   is unsupported. Replaced with an explicit `bottom` parameter.

3. **Header drawn before the body.** Scrolled text collided with the search box,
   masked only by an 8px rect. Fixed by drawing the body first and letting the
   opaque top strip and footer clip it. **Do not reorder the frame pipeline.**

4. **Scroll keys clamped against a stale `maxscroll`.** `maxscroll` is only
   computed during a layout, which happens in `draw_body`, *after* key handling.
   A PgDn arriving in the same frame as a view change was clamped to 0 and did
   nothing. Fixed by moving all clamping into `draw_body` and letting handlers set
   unclamped targets. The test that caught this crammed all keys into one frame;
   the harness then gained a frame-boundary sentinel so keys can be delivered one
   per frame, as a real user produces them.

5. **Family names outranking entry names** — the worst of the batch. Every entry
   indexed its family as a search key, so `strings` matched Double Bass, Violin,
   Viola, Cello, Pizzicato *and* String Section all at score 0, and the
   alphabetical tie-break gave **Double Bass**. Same for `percussion` → Bass Drum
   and `woodwind` → Alto Flute. Fixed with a per-key penalty: family keys carry
   `pen = 25`.

6. **A short alias claiming a long query.** `bassson` (a typo for bassoon)
   resolved to **Double Bass**, because the rule "query starts with key" matched
   the alias `bass` at score 15, beating the edit-distance match to Bassoon at 41.
   Fixed by requiring the key to be ≥60% of the query length and raising that
   tier's score to 24.

7. **A long `facts` key silently dropped.** Key lines were attached to rows
   produced for the *value*; if the key wrapped to more lines than the value, the
   extra lines vanished. Replaced with a proper `kv` row type emitting
   `max(#keylines, #vallines)` rows.

8. **Prose haystack rebuilt per keystroke.** The fallback search concatenated
   every entry's summary and all items on every keystroke. Precomputed into
   `en.haystack` at load.

9. **Bitwise operators.** `gfx.mouse_cap & 1` requires Lua 5.3+. Replaced with
   arithmetic `cap(bit)` for maximum compatibility across REAPER versions.

Also hardened without a failure first: `SCRIPT_FILE` nil-guard falling back to the
resource path; word-splitting in `wrap()` for words wider than the column, which
survives a 60px-wide window.

---

## 5. Testing

`tests/harness.lua` is a headless stand-in for the `gfx` and `reaper` APIs — about
136 lines, stubbing drawing, fonts, key queue, mouse, ext-state and the defer
loop. It records every `drawstr` twice: as a bare string in `drawn`, and with its
pen position in `placed`. The positions are what let a "page" be reconstructed as
text and inspected — sorting the recorded draws by `y` then `x` prints the composed
page — and what let a test click on something, since `gfx.rect` is a no-op here
and a drawn row leaves no other trace. (The position record was added in the
folding round; this section claimed it existed before it did.)

`tests/run.lua`, 174 checks in nine sections:

- **Data integrity** — both databases merged; unique ids; required fields; every
  one of 1,520 items cited; every citation naming a declared source; every
  `BEL` citation carrying a page; every `related` and `instruments` id
  resolving.
- **Search ranking** — 102 query/expectation pairs, covering aliases, prefixes,
  punctuation (`b-flat clarinet`, `'cello`) and typos (`tromobne`, `bassson`,
  `Bernard Hermann`).
- **Rendering** — all 123 entries at 760×680, 470×380 and 1400×900, plus survival
  at 200×150, 120×120, 60×400 and 3000×200.
- **Interaction** — arrows, Enter, Esc, Alt+Left, F1, header button clicks, chip
  clicks, wheel and page scrolling, the reverse links, no-result view, prose
  fallback.
- **Citation precision** — no bare `BEL`, `IDIO`, `HUG`, `BERL` or `ACTOR` tag (all
  five have been read, so a bare tag is now an un-upgraded citation rather than an
  honest limit); every declared source actually cited somewhere; no source missing
  from the Sources page order; and no `BERL`-only item quoting the copyrighted
  translation at length.
- **Index folding** — closed on a first run and short enough not to scroll; every
  family listed with a count taken from the data; click to open one, click again
  to close it; Ctrl+Right and Ctrl+Left for all; the open set surviving a reload;
  and search still reaching an entry inside a closed family.
- **Colour scheme** — `C` parsed out of the script source: R < G < B in every grey,
  `accent` and `bg` matching the shared values, `warn` not a shade of the accent,
  `control` lighter than `bg` with `ink` readable on it, the accent used no more
  than four times, no `C.accent2`.
- **Punctuation** — 17 pattern-metacharacter queries (`%`, `.*`, `^horn$`, `\`)
  must not break search or the no-result view.

Measured performance (harness, so indicative only): both databases load in 5.6 ms;
steady-state 0.18–0.24 ms per frame; a full relayout ~3 ms. `gfx.measurestr` is
slower in REAPER than in the stub, so expect relayout in the low tens of
milliseconds — it only happens on keystrokes and resizes.

---

## 6. Final shape

Figures are current as of the last commit; §6a records what the Belkin round
changed.

| File | Lines | Purpose |
| --- | --- | --- |
| `Orchestration Helper.lua` | 1,223 | GUI, search, layout, input |
| `orchestration_data.lua` | 4,647 | 73 entries: instruments, sections, cross-group topics, craft, character, acoustics, listening, playability |
| `orchestration_composers.lua` | 1,998 | 50 entries: composers |
| `tests/run.lua` | 623 | the 174-check suite |
| `tests/harness.lua` | 138 | headless `gfx`/`reaper` stand-in |
| `tests/audit-aliases.lua` | 55 | alias collision report |
| `tests/audit-sources.lua` | 92 | citation coverage per source tag |
| `README.md` | 343 | user documentation, bibliography |
| `CLAUDE.md` | 384 | guidance for future Claude sessions |
| `COLOUR.md` | 121 | the colour scheme, kept by hand |
| `MUSIC-THEORY.md` | 828 | the theory the data files are instances of |
| `docs/SESSION-LOG.md` | 998 | this file |
| `docs/adr/` | 13 files | architecture decision records, one per decision |

**123 entries, 1,520 cited items, 11 source tags** (`RK`, `BERL`, `SIN`, `WP`,
`BEL`, `HUG`, `IDIO`, `ACTOR`, `OMT`, `MOD`, `FILM`).

By family: Strings 6, Woodwind 11, Brass 6, Percussion 13, Plucked 3, Voices 2,
Combining 7, Craft 11, Character 11, Reference 4, Composers 36, Film Composers 13.

By kind: 33 instruments, 49 composers, 22 topics, 8 sections, 10 moods,
1 technique.

Commits on `claude/sharp-hawking-kh7a7a`:

- `0a7d3a3` — the script, the instrument/section database, tests, README.
- `222df1c` — composer entries, reverse links, extended tests.
- `b295b2c` — CLAUDE.md and this session log.
- `cdeb280` — Belkin: craft topics, character glossary, `BEL` upgraded to page
  citations.
- `65ab837` — documentation verified against the repo; the broken alias one-liner
  replaced by `tests/audit-aliases.lua`, §6 rewritten, stale figures corrected.
- `3d5a9db` — collapsible index, the shared colour scheme, `COLOUR.md`,
  `tests/audit-sources.lua`.
- `f682700` — `IDIO` and `HUG` upgraded to located citations, the balance-ratio
  and spectrum material, *Where to Hear These Combinations*, `MUSIC-THEORY.md`.
- this round — Berlioz cited directly as `BERL`, `ACTOR` split out of `MOD`,
  *Writing Playable Music*, and editorial rule 6 on copyrighted translations.

---

## 6a. 19 September 2026 — Belkin's *Artistic Orchestration*

The user supplied a zip of Alan Belkin materials after the composer work was
done: seven chapter pages saved from alanbelkinmusic.com, plus `bk-O-O.pdf` —
the complete 65-page *Artistic Orchestration* (© 2001, 2008), which carries the
author's own permission: "The material may be used free of charge provided that
the author's name is included."

The seven HTML pages are the web edition of the same book, chapter by chapter, so
they were converted and skimmed for anything the PDF lacked, found to duplicate
it, and then set aside: the PDF is the citable copy because it has page numbers.
Note what text extraction loses — Belkin's own notated examples and their audio
live on his site, and the score images do not survive extraction. His
"(repertoire example)" pointers into the standard repertoire do survive, and those
are what the entries quote.

This mattered for two reasons.

**It upgraded a source's precision.** `BEL` had been tag-only, because the
earlier material came from search summaries. With the author's PDF in hand, every
existing `BEL` claim was re-verified:

- Five verified word for word and were upgraded to page citations (p.7, p.35,
  p.40 ×2, and the plane-of-tone definition at p.39–40).
- **One did not.** An item phrased "the single most important principle to grasp
  in orchestration is: Planes of Tone" is not in this book — it came from a
  search summary of a different or earlier Belkin text. It was rewritten to what
  the book actually says, and the term credited to D. F. Tovey, as Belkin credits
  it.

The suite now fails on any bare `BEL` citation without a page, so the tag-only
habit cannot creep back. `CLAUDE.md` rule 4 was rewritten to be per-source and to
say explicitly what to do if a full text for `OMT`, `IDIO`, `MOD` or `FILM` ever
arrives: re-verify, then upgrade.

**It filled real gaps.** Belkin writes about what none of the other sources
systematically covers — his stated reason for writing the book — so almost none
of it duplicated what was already there. Twenty new entries:

- **Craft (9):** orchestration and form; the five-group scale of timbral
  contrast; planes of tone with its four types of background movement; sustained
  vs dry sound; orchestrating counterpoint; the tutti and its three organising
  methods; accompanying a soloist; orchestrating dynamics; and the good/poor
  orchestration checklists.
- **Character (11):** the reverse lookup — type a mood, get the scoring. Ten
  characters from his Appendix 2 plus an index entry carrying his caveats, which
  are emphatic and were reproduced rather than paraphrased: used as a recipe book
  these become clichés.

Ten existing entries also gained page-cited sections: strings (crossing,
pizzicato as percussion), woodwind (each one "three instruments in one", the oboe
deciding the blend, thickness with strings, completing the top of a brass chord),
brass (horns as alto instruments, high/low specialists, trumpets empty in wide
spacing), percussion (the five functions; wet/dry by material), voice, range,
balance (Koechlin's loudness vs volume), doubling (heterophony, partial,
piece-meal) and oboe.

**A third disagreement worth recording.** Belkin's study order —
Mendelssohn, Tchaikovsky, Bizet, Mozart, Beethoven, Wagner, then Ravel/Mahler/
Strauss — conflicts with Rimsky-Korsakov's advice that "classical music will
prove of negative value" to a student and that Mozart and Haydn are of no further
use. Both are now given in the `composers` entry, with a note that they are
answering different questions: Rimsky-Korsakov was arguing in 1891 against a
conservatoire tradition, Belkin is grading by technical complexity.

**One search bug introduced and caught.** Adding a `dynamics` entry created an
exact-alias collision with `balance`, which already claimed the word; the
alphabetical tie-break sent "dynamics" to the wrong page. Fixed by removing the
alias from `balance`. A collision audit over both files found five in total; the
other three (`drums`, `basses`, `plucked`) were left alone because both entries
are a fair answer and the user can arrow between them. The audit one-liner is now
in `CLAUDE.md`.

Environment notes from this round, also recorded in `CLAUDE.md`: `poppler-utils`
would not install (404 from the archive) and `pypdf` crashes on import because
the system `cryptography` wheel panics under pyo3 — blocking that module in
`sys.modules` first makes `pypdf` fall back to its no-encryption provider and
work fine on an unencrypted PDF.

After this round: **120 entries, 1,360 cited items, 8 source tags, 142 checks.**

---

## 6b. 19 September 2026 — a collapsible index and the shared colour scheme

Three requests in one round: whether any sources are incomplete, whether the
index families could be made collapsible, and a colour scheme to match the
user's other projects (`COLOUR.md` from *Starting Blocks* was supplied).

### Which sources are incomplete

Answered by counting rather than from memory, which needed a script:
`tests/audit-sources.lua`. It reports items per tag, how many carry a page or
chapter, and how many entries use it.

| tag | items | located | verdict |
| --- | ---: | ---: | --- |
| `RK` | 737 | 100% | complete, by page |
| `SIN` | 251 | 100% | complete, pages approximate (no page breaks in the transcription) |
| `BEL` | 243 | 100% | complete, by page |
| `WP` | 48 | 0% | read in full; the article has no pages to cite |
| `FILM` | 77 | 0% | **search summaries only** |
| `MOD` | 62 | 0% | **search summaries only** |
| `IDIO` | 14 | 0% | **search summaries only** |
| `OMT` | 1 | 0% | **search summaries only** |

So 154 of 1,360 items (11%) rest on a source never read in full. `WP` is
deliberately separated: being tag-only is a property of a web article, not a gap
in the reading. Writing that distinction into the audit caught an error in
`CLAUDE.md`, which had listed `WP` among the sources cited *by page* since the
file was written.

A first version of the audit matched any run of capitals as a tag, so it counted
`SIN ch.VIII` as a source called `VIII` and reported `SIN` one item high. It now
matches only tags declared in a `SOURCES` table — the same class of bug as the
alias one-liner in §6, and the same lesson.

### Collapsible index

Possible with no new REAPER capability, because the two-stage layout already does
the work: `layout()` emits rows with absolute `y`, so a fold is just *don't emit
the chips*. The decisions worth keeping:

- **Closed by default**, which is what makes the change worth having: the window
  opens as the search box over twelve family bands instead of 120 chips.
- **The open set is persisted by family name**, tab-separated, under `ExtState`
  key `open`. A bitmask over the `rank` order was rejected: adding a family later
  would shift the bits and a new family would inherit a neighbour's saved state.
  By name, it simply starts closed.
- **Ctrl+Right / Ctrl+Left** for all-open and all-closed. No unmodified key was
  available: every printable character 32—126 goes into the search box.
- **The disclosure triangle is drawn from `gfx.rect`**, in `marker()`. `gfx` may
  have a triangle primitive, but the API reference is not in the repo and this
  was not the round to find out — `gfx.rect` is used throughout and is known to
  work. The first draft called `gfx.triangle` and was replaced before it ran.
- **Hover is gated on full visibility.** A `fold` row tests
  `y >= top and y + h <= bottom` before testing the pointer. Without it a band
  scrolled under the opaque top strip lights up under a pointer nowhere near it
  — the same hazard the frame-pipeline ordering exists to avoid, reappearing in
  a new row type.

The harness could not test a click on something whose position it did not record:
`gfx.rect` is a no-op there, so a drawn row left no trace but its text. Added
`_H.placed()` and `_H.find(s)`, which return the pen position of a `drawstr`.
`drawn` keeps its old shape, so no existing test changed.

### The colour scheme

Taken from *Starting Blocks*: a cool grey ramp, one yellow for whatever is
switched on, dark ink on light controls. `C` was rewritten keyed by role and
built from `hex(0xRRGGBB)` so it can be read against `COLOUR.md` directly.

The judgement call was the accent. The old palette had **two** decorative
accents — amber item labels, blue section headers — and the scheme allows none:
the accent marks state, not structure. Both came off the ramp, so hierarchy on an
entry page now rests on weight, size and lightness. The accent is spent on three
things only: the current view's button, the selected match chip, and the caret.

The index chips were *not* made light-grey controls, even though the scheme's
control fill is light and this app's chips are clickable. 120 light pills would
dominate a reading surface; they are treated as frames off the ramp instead,
which is what the source file's own rule 3 asks for — “if a second thing wants
the accent, it probably wants the ramp instead”.

Two consequences found by looking at the result rather than by reasoning:

- Section headers at `#BFC5CE` were **dimmer than the item labels beneath them**
  at `#F2F4F7`. Left as is, on the grounds that caps, a smaller size and a solid
  rule already mark a divider, so it need not also win on brightness.
- The rule under each header was drawn at **28% alpha of the header colour**,
  which was fine for a saturated blue and invisible for a grey. It now takes
  `C.line` at full alpha, which is the scheme's own separator.

The mechanical parts are checked rather than trusted: R < G < B in every grey,
`accent` and `bg` matching the shared values exactly, `warn` not a shade of the
accent, `control` lighter than `bg` with `ink` readable on it, and `C.accent`
appearing no more than four times with no `C.accent2` at all.

What is still unverified is everything that matters most: **the scheme has been
applied but never seen.** Nothing here has run inside REAPER.

After this round: **120 entries, 1,360 cited items, 8 source tags, 165 checks.**

---

## 6c. 19 September 2026 — three full texts, and the REAPER API reference

The user supplied five files: the ReaScript overview and the generated REAPER API
function reference, and zips of *The Idiomatic Orchestra*, Hugill's *The Orchestra:
A User's Manual* and *Open Music Theory*. Three of the four sources the previous
round had named as incomplete.

### The API reference settled two open questions

- **`gfx.triangle` exists**: "Draws a filled triangle, or any convex polygon." The
  disclosure marker had been built from stacked `gfx.rect` calls precisely because
  the reference was not in the repo and the call could not be verified. It now uses
  `gfx.triangle`. The caution was right at the time and is recorded here rather than
  deleted, because the reasoning still applies to the next unverified call.
- **Zero `ImGui` matches, 59 `gfx.` entries.** The no-ReaImGui constraint is a
  property of the API, not a preference, and can now be stated as a count.

Three facts worth having that were not previously known:

- `gfx.mouse_cap` bit 4 is "Control (Windows) or **Command** (macOS)", so the index's
  Ctrl+Left/Right are Cmd+Left/Right on a Mac. Bit 32 is the Windows key, or Control
  on macOS.
- `gfx.getchar` returns Ctrl/Cmd+A..Z as **1..26**, safely below the 32–126 range the
  search box accepts, so a modified key cannot reach the query by accident.
- `drawstr` flags: 1 centre horizontally, 2 right justify, 4 centre vertically, 8
  bottom justify, **256 ignore right/bottom**. The script's ubiquitous
  `drawstr(s, 256)` means "do not clip", which had been assumed rather than checked.

Also available and unused, worth knowing before writing a workaround: `roundrect`,
`arc`, `gradrect`, `muladdrect`, `blurto`, `setcursor`, `showmenu` (a real popup
menu), `loadimg`/`blit`, `getdropfile`.

### The Idiomatic Orchestra: all fourteen claims confirmed

The opposite outcome to the Belkin round, and worth recording as the other
possibility. Every one of the fourteen existing `IDIO` claims was re-checked against
the real chapters and **all fourteen held** — several word for word. So the citations
were upgraded to name chapters rather than rewritten, and `IDIO` went from 14 items
to 77, the chapters carrying far more than the summaries had shown.

The substantial additions, all new to the app:

- **The balance ratio.** Rimsky-Korsakov's experience as four countable numbers:
  string group 2, woodwind 1, horn or saxophone 2, other brass 4. Four clarinets to
  match one trumpet. With the rules of use — forte only, divisi notes count 2, omit
  timpani — and, importantly, its limits: in a *Heldenleben* tutti it correctly ranks
  a trombone melody (16) over a woodwind flurry (6–7), but elsewhere a countermelody
  scoring 2 emerges over a subject scoring 12, because the subject is a near-immobile
  ostinato.
- **Final-chord weighting, measured.** Brahms 2 = 9/8/35 (17/15/67 per cent); the 1st
  and 4th similar. Two instructive departures: Strauss *adds* four horns during a
  diminuendo and moves brass onto the root; Mahler's 6th weights the third, because
  the piece is about the minor third winning.
- **The four kinds of doubling do different things.** Perfect unison fuses colour and
  adds density but volume is "only partly affected"; octave doubling "will always
  result in an increase in volume"; parallel doubling adds more of both again. This
  distinction was the single most useful thing in the text, and the app had it only
  in part.
- **Mixture.** Building an instrument that does not exist, by scoring a note's own
  overtones softly enough to pass for overtones. The Bolero horn/piccolos/celesta
  case, including the two details that make it work: overtones are fixed intervals
  independent of tonality, so Ravel notates the 2nd overtone of a C major melody in G
  major; and individual dynamics keep the added parts below audibility as themselves.
- **Formants and spectra** — a new entry, *Overtones, Formants and Penetration*.
  Which sounds carry high formants (the "hiss" that penetrates) and which are weak in
  overtones (and so blend, and can supply artificial ones). The counter-intuitive
  one: a low oboe is far more penetrating than a high one.
- **Chord acoustics.** Rimsky-Korsakov's spacing rule already had the *what*; this
  supplies the *why* (a low note's strongest overtones land in the middle of the
  hearing range, where the ear resolves pitch best) and generalises it beyond tonal
  music. Plus: dissonance softens with register spread, and a minor second is "far
  less harsh" on two low flutes than on two low oboes.

### Hugill: split out of MOD as its own tag

Read in full, so `HUG` was created and the `MOD` umbrella narrowed to what remains
unread. Hugill's site is mostly an **index of the Philharmonia's recorded archive** —
composer, work, recording, bar or figure, and a one-line description of the scoring —
rather than prescriptive prose. That suggested a use the app had not had:

- **A new *Where to Hear These Combinations* entry.** For each doubling the
  encyclopaedia calls standard, somewhere in the repertoire to hear it. Violas +
  clarinets in Mahler 5; pizzicato strings + bassoon in the same movement; trumpet +
  flute in octaves at Bolero Fig. 5, which is the artificial oboe; horn + celesta +
  two piccolos at Fig. 8, which is the mixture. This turns a recommendation into
  something checkable, which this app needs more than most: the Idiomatic Orchestra
  warns that the literature's "endless tables of well-sounding combinations" are "an
  ambitious attempt at systematization that only too rarely has proved to be useful
  in practice" — and this app is such a table. That warning is quoted in the entry.

His prose also supplied the woodwind lineups (double, triple, quadruple, with triple
"the standard lineup for most symphony orchestras"), the brass lineup, section sizes,
the four-horn part convention, the bumper horn, and the practical warning about
leaving players time to change instruments and beaters.

**One wording bug found.** The `orchestra` entry read "2 of each with one auxiliary
player per family (so 3 flutes with piccolo…)", where the parenthesis reads as 3
flutes *plus* a piccolo — Hugill's *quadruple* lineup — while the leading clause
describes his *triple*. Rewritten as his three named lineups.

### Open Music Theory: no orchestration chapter

The download is 97 chapters of harmony, counterpoint, form, post-tonal theory and
pop/rock analysis, and does **not** include "Core Principles of Orchestration" — the
one chapter `OMT` is cited for. So the single `OMT` citation could not be upgraded,
and that source remains the one genuinely stuck at tag-only. Reported rather than
worked around.

The material was not wasted: it is the backbone of Part two of `MUSIC-THEORY.md`,
which is the vocabulary the orchestration sources assume without defining.

One filename was misleading:
`IMSLP…Koechlin_Charles_Traite_de_l_orchestration_Vol_2.html` is a misnamed save of
Hugill's Woodwind Section page, not Koechlin. Koechlin is still unread, and both
Belkin and the Idiomatic Orchestra lean on him — the latter noting that the *Traité*
"has never been translated".

### MUSIC-THEORY.md

The user asked for everything learned about the theory in one file. Part one is
orchestration, organised by principle rather than by instrument, with the
disagreements between sources named. Part two is the wider theory from Open Music
Theory. It ends with a gaps section, including one thing this round could not
resolve: an item under the String Section's "Belkin's practical notes" heading quotes
"strings generally balance themselves regardless of voicing" but is tagged `MOD`.
Either the words are Belkin's and it needs a page, or they are not and the heading is
wrong; settling it needs the Belkin PDF, which is not in the repo.

### Citation discipline, now enforced

Three new checks, because two sources had just been upgraded and a bare tag is now a
mistake rather than an honest limit: no bare `BEL`, `IDIO` or `HUG`; every declared
source actually cited somewhere; no source missing from the Sources page order. The
first was verified to fail by temporarily breaking a citation, rather than trusted
because it passed.

The audit script needed fixing too. It counted a citation as located only when it
matched `p.` or `ch.`, which made every title-based `IDIO`/`HUG` citation look bare.
It now accepts a page, a chapter or a title.

After this round: **122 entries, 1,472 cited items, 9 source tags, 171 checks**, and
dependence on never-read sources down from 154 items to 137.

---

## 6d. 22 September 2026 — Berlioz direct, and the modern teaching text

Two files: a zip of the ACTOR Project's Timbre and Orchestration Resource, and the
Berlioz *Treatise on Instrumentation and Orchestration* from the Hector Berlioz
Website. Both were named in the previous round's shopping list.

### Berlioz stops being an intermediary

Editorial rule 5 existed because Berlioz, Lavignac, Gevaert, Stone and Forsyth were
all quoted *as Singleton quotes them* — the app had about twenty Berlioz items, all
tagged `SIN`. Berlioz can now be cited directly as `BERL`, and he is the earliest
source in the project by eighty years.

His wording in this translation does not match the 1917 translation Singleton uses,
so nothing could be verified by string search; the existing items had to be checked
against his **substance**. They hold. But the treatise also produced the most
interesting single find of the whole project:

**Berlioz and Rimsky-Korsakov disagree about doubling the violins in octaves.**
Rimsky-Korsakov calls Vns I / Vns II at the octave "a very common process used for
all kinds of melodic figures" (`RK p.40`). Berlioz grants that this is the common way
to give a violin passage power, and says that unless the passage lies high, putting
*all* the violins in unison is far better — citing the end of the first movement of
Beethoven's Fifth. He also rules out a case Rimsky-Korsakov permits: reinforcing a
violin unison with violas an octave below, which he calls too weak and out of
proportion, adding a buzzing that obscures the violins rather than strengthening
them; put the violas with the 'cellos instead.

Both are now on the `violin` page next to each other, with register as the deciding
factor, and the disagreement is named in editorial rule 3 as a second worked example
alongside oboe + clarinet. A third disagreement surfaced too: Berlioz thinks a
trombone doubling the bass line throughout is about the most vulgar thing in
orchestration, where Rimsky-Korsakov is relaxed about it.

Other material new to the app, all of it things no later source here states as
clearly:

- **Build the orchestra to the work**, not the reverse; and repertoire decides the
  string count, because a large string body is too loud for the delicate wind writing
  in Haydn and Mozart.
- **There are two systems.** Invert the string-dominant scheme and the strings become
  the bridge to a wind-and-brass orchestra, softening brass brilliance or lending
  warmth, their tremolo able to make a drum roll musical by blending with it. The same
  bridging function the `blend` entry catalogues, reached from the other side.
- **Placement is compositional.** Groups in dialogue must be far enough apart to read
  as dialogue, and the composer should mark the layout in the score. Uniform
  placement of instrument masses is "one of the greatest obstacles" to genuinely new
  large-scale work. Percussion excepted: they drag at a distance from the conductor.
- **There is no open-air music.** Reflectors are indispensable; a thousand winds and
  two thousand voices in an open plain would not have a twentieth of the effect of
  eighty players in a good hall. Street bands confirm rather than contradict it.
- Viola cautions (Méhul's *Uthal*, written for violas without violins, was found
  unbearably monotonous), when to separate 'cellos from basses, four bassoons written
  as three parts with the lowest doubled an octave down, and quiet trumpets against
  the convention.

### A new editorial rule, because of who owns the words

The treatise is public domain. **The translation is not** — it reserves all rights
explicitly. Facts and ideas are not copyrightable, but a translator's prose is their
work, so the rule added as **editorial rule 6** is that `BERL` items state Berlioz's
substance in the encyclopaedia's own words rather than reproducing the translator's
sentences. Where Berlioz is quoted verbatim anywhere in the repo it is from the older
public-domain translation Singleton uses, and the item carries `SIN` as well.

This is enforced rather than trusted: the suite fails any `BERL`-only item with a
quoted run of more than twelve words, and that check was verified to fail by planting
one. The rule is written to generalise, because the next copyrighted translation or
edition of an old text will raise the same question.

One scope limit recorded honestly: the translation is a **selection**, omitting
roughly the third of the treatise given to instrument ranges and mechanism. That is
the right third to lose for this project, but `BERL` is not complete coverage of
Berlioz on any instrument.

### ACTOR turns out to be a real textbook

The zip is *Extreme Orchestration* by Don Freund and David Cutler (February 2024) —
not a reference database but the present-day teaching text `MOD` had been standing in
for. Split out as `ACTOR`, cited by chapter.

Its best contribution explains something the app already asserted. Belkin warns about
"grayness" from too much literal doubling; Freund and Cutler supply the mechanism:

> mixing many colours of paint gives grey or black, and combining many instruments
> cancels the unique qualities of each

so flute, clarinet, trumpet, marimba and violin in unison do not sound five times as
colourful — they sound generic. With the corollary that colour is contextual, never
absolute: a single clarinet is far less colourful over saxophones than over strings,
and the generic dense combination can be the most striking thing in a piece if it
follows solo writing.

Also new:

- **In an octave doubling, mixed timbres carry further than matched ones** — oboes
  and clarinets each in octaves project better than either pair in unison. The flute
  is the exception (weak low register), and brass is the case where matching wins:
  octaves between trumpets and trombones are the strongest brass doubling available.
- **Skip a gradation.** The concrete form of Belkin's four-level advice: mf to f is
  negligible; mp to f or mf to ff registers. Players under-play p and mp and respond
  to extremes.
- **A doubling can exist for the player, not the listener** — Strauss gives horns at
  the top of their range security with a unison trumpet doubling.
- A new Craft entry, **Writing Playable Music**: difficulty accumulates across a
  movement rather than per bar; "professional" means paid, not flawless; string
  players practise scales so scalar writing comes off where leaps will not; changing
  a note or two can make an unidiomatic passage far easier without losing it; and
  descriptors (*boldly, whispering, crunchy, like a bad joke*) carry what notation
  cannot. It gathers the playability material that had been scattered across Berlioz,
  the Idiomatic Orchestra, Hugill and ACTOR.

After this round: **123 entries, 1,520 cited items, 11 source tags, 174 checks**, and
dependence on never-read sources at 136 items — `FILM` 77, `MOD` 58, `OMT` 1.

---

## 6e. 23 September 2026 — architecture decision records

No new source material. The user asked for `CLAUDE.md` and this log to be updated, and
for the big decisions to be written up as architecture decision records.

### Why ADRs earn their place here, given this log already exists

They answer a different question. This log is a narrative: what happened, in order,
with the bugs and the dead ends and the things that turned out to be wrong. It is long
and it is chronological, which makes it good for understanding how the project got here
and bad for answering "can I change this?"

An ADR answers only that: *why is it like this, and what did we give up?* Twelve of
them now live in `docs/adr/`, one file per decision, each carrying Context, Decision,
Consequences and — the addition worth noting — **Enforcement**, naming the check in
`tests/run.lua` that stops the decision being undone silently, or saying plainly that
there is none.

That last field turned out to be the most useful part of writing them, because it
sorted the twelve decisions by how exposed they are:

- **Well defended.** ADR 0005 (citation precision), 0007 (paraphrasing copyrighted
  translations), 0010 (the index folds), 0011 (the colour scheme) and 0012 (the
  harness) are all enforced by tests that fail loudly.
- **Partly defended.** ADR 0002 (data drives layout) and 0003 (two databases) are
  caught indirectly — the suite renders every entry and checks id uniqueness across
  both files, which catches most violations without naming the decision.
- **Undefended.** ADR 0001 (`gfx` only), 0004 (consensus only) and 0006 (disagreement
  is content) cannot be mechanically checked at all; they need a reader. And **ADR
  0008 (the frame pipeline order) is the most exposed decision in the project**:
  reordering those four calls reintroduces the original collision with no error, and
  the harness cannot see it because `gfx.rect` is a no-op there. That is now stated in
  the record rather than only implied by a "do not reorder these" comment.

### What the documentation audit found

Two claims in `CLAUDE.md` had gone stale in the previous round, both from editing a
list without re-reading the sentence around it:

- Rule 4's new bullet read "`IDIO`, `HUG`, `ACTOR`, `BERL` — **Neither** source has
  page numbers, but **both** name their pages" — singular-pair wording left over from
  when the bullet covered two sources. Rewritten, and the two things worth knowing
  about how those four got their locators pulled out as sub-bullets.
- The invariants paragraph still said the suite enforces "every `BEL` citation carrying
  a page", which had been true two rounds earlier. It now lists all five read-in-full
  sources, and the three other checks added since (no long `BERL` quotation, every
  declared source cited, no source missing from the Sources page order).

Neither was caught by a test, because both are prose about tests. The pattern is the
one recorded in §8: a documentation claim about a count or a list is a claim to check.

`CLAUDE.md` now cross-references the relevant ADR from each section that has one, so
the pointer sits where someone about to break the rule is already reading, rather than
only in a list at the top.

### One figure corrected

ADR 0003 initially said the composers file held 50 entries "against the original 73".
The data file holds 73 entries *today*; it held 70 when the composers were added.
Corrected to say both. Every other numeric claim across the twelve records was checked
against the repo before committing — entry counts, item counts, check counts, the
`gfx` function count, the accent-use count, and the number of bugs found in round one.

After this round: **123 entries, 1,520 cited items, 11 source tags, 174 checks**,
12 decision records, and no change to the script or the data.

---

## 6f. 14 October 2026 — the window's words, to Apple's writing guidelines

Part of a sweep across all of the user's repositories after Noterator's
decision 0053. ADR 0013 holds the rules; this is the route.

- **What changed on screen.** `SOURCES` / `INDEX` / `HELP` became **Sources**,
  **Index**, **Help**; "How to use it" became "How to Use It"; the placeholder
  lost its three full stops ("Search for an instrument, section, composer or
  mood"); help lines start with a capital and end with a full stop; "move the
  caret" became "Move the cursor"; " - " became an em dash and straight quotes
  curly; the footer reads "Click a family to open it · Ctrl+Right opens all ·
  …"; the load failure says what to do instead of "Error:".
- **Keys on a Mac.** The help, the footer and the index summary showed
  `Ctrl+Right` and `Alt+Left`, which on a Mac are Command and Option. They
  now come from `KEYNAME`, chosen once from `GetOS`: ⌘→, ⌘←, ⌥←, ↑ ↓, Return on
  macOS, words elsewhere. Not yet seen in REAPER: whether REAPER's `gfx` font
  on macOS draws ⌘ and the arrows has only been reasoned about (it draws "·"
  already, and macOS falls back to a font that has them). If they show as boxes,
  `KEYNAME`'s Mac half is the only place to change.
- **Content left alone.** A screen check for spaced hyphens and straight
  quotes first ran over an entry page and failed on the Horn's quoted
  Singleton text. That is content, so the check was narrowed to the window's
  own pages (index, help, no-result). Section headings, fact keys and item
  labels in the data (156 lines) took em dashes, en dashes in ranges
  (`3–4 wind`) and curly apostrophes (`’Cellos`, `Belkin’s verdict`); the
  `--` in the bridge pairs (`Bassoon -- Horn`) became an en dash.
- **Fit.** The footer grew; its separators were tightened to single spaces so
  it stays about the length it was.
- **Verification.** 180 checks pass (174 before, six new). The four new wording
  checks were run against the old script and all failed, as did the three
  existing checks whose expected strings changed.

## 6g. 15 October 2026 — the rest of Apple's HIG Foundations

The same sweep, after Transient Shuffler: the user sent the 19 Foundations pages
and asked for every repository to meet them. ADR 0014 holds the rules and
`docs/apple-hig-review.md` the page-by-page review; this is the route.

- **Contrast first, measured.** `dim` was 4.7:1 on the ground, `faint` about
  3.2:1 and the "Use sparingly" red 3.4:1. Apple's Dark Mode page asks 7:1 for
  small text. `dim` is `#BAC0C9` now, `faint` `#B0B6C0`, and a warning's words
  `#FF9E96`; the red keeps the rule under it. The colour test read role names
  with `%w+`, so `warn_text` showed up as a role called `text` failing R < G < B;
  it reads `[%w_]+` now.
- **Text Size was nearly free.** Every measure already went through `S()` for
  Retina, so the size is one more factor in `SCALE`. The work was the button
  (a `gfx.showmenu`, settled for a quarter of a second after it closes, as
  ScaleView learned) and the keys, which have to be tested before the search box
  takes `=`, `-` and `0` as text.
- **Tab, by hand.** ReaImGui gives the sister scripts a focus ring for one flag;
  `gfx` has nothing. Hotspots are only registered for what is on screen, so Tab
  could not be built from them: `build_focus` walks the layout's rows instead,
  every family and name with its place on the page, and Tab scrolls to one out
  of sight.
- **The harness learned to see rectangles.** `gfx.rect` was a no-op, so a ring,
  a bar or a 28-point button left no trace. It now records each with its colour,
  and `drawstr` records its colour too, which is what let the contrast check run
  over every string on five pages rather than over the colour table.
- **Two test mistakes, both instructive.** Each `_H.run` starts the script
  afresh, so a Tab queued before the first frame met an empty focus list; the
  tests queue a frame first. And the text cursor is a yellow rectangle, which the
  first button count took for a sixth button.
- **Verification.** 207 checks pass (180 before, 27 new). Each of 21 rules was
  broken on purpose with a copy of the repository, and the suite failed every
  time.

## 6h. 16 October 2026 — the final HIG sweep

The user asked for a last pass over the 19 Foundations pages, to be sure nothing
a custom window can do was left out. The review's *Final sweep* table has every
verdict; ADR 0014 a dated section. The route:

- **The system font, after all.** The first pass said `gfx` could not name it
  reliably. It can be asked for and checked: `gfx.getfont()` returns the face
  really used, so `.AppleSystemUIFont` (or `SF Pro Text`) and `Segoe UI` are
  tried and kept only if they come back, as Transient Shuffler's JSFX does. The
  harness now has a list of faces "the system has" and substitutes the first for
  any other, the way an OS does.
- **Edges no one could see.** A chip's fill is 1.1:1 on the ground, so its shape
  was invisible and only its words said "click me"; the search box's edge was
  1.4:1; the scrollbar's grab 2.6:1 on its track. All three take `#6D7581`.
- **200% in a narrow window found three real faults** that 100% hid: the footer
  ran off the right edge, "+N more" could be drawn past it, and the search box's
  hint was clipped mid-word. The header's buttons, which already crowded below
  about 500 points, now take a second row. A check that no string ends past the
  edge, on three pages, holds all of it; the harness records each string's width
  to make that possible.
- **The reading column was measured, not assumed.** Seventy characters is the
  usual figure; in the 760-point default window it pushed the last family band
  under the footer, undoing ADR 0010's point. A hundred leaves the default window
  as it was and still stops a 1800-point window running lines of 250 characters.
- **The title is retitled with `gfx.init(name)`**, which REAPER documents for an
  open window. The harness's `gfx.init` had reset the size on every call; it now
  keeps it, as REAPER does.
- **Verification.** 219 checks pass (12 new). Eleven rules were broken on purpose
  in a copy of the repository and the suite failed each time - after one miss:
  taking away the room kept for "+N more" passed at first, because at 460 points
  the matches for "horn" happen to end short of the edge. A scan of widths found
  500 points puts it past the edge, and the check now looks there too.

## 6i. 24 October 2026 — the Mac app

Asked for: Orchestration Helper as a native Mac app for Apple Silicon, built by
GitHub Actions. Built as a host for the unchanged script (ADR 0015) rather than a
rewrite.

- `macos/host.c` (portable C) gives the script `gfx` and `reaper` around Lua
  5.4: about twenty calls, the list `grep -o "gfx\.[a-z_]*"` gives. `gfx` is a
  plain Lua table, as in REAPER, so the script's own reads and writes of
  `gfx.x`, `gfx.clear` and `gfx.mouse_wheel` need nothing.
- `macos/mac.m` draws into a CoreGraphics bitmap at the screen's density and
  hands a snapshot to the view on `gfx.update`; text is CoreText, the system
  face when the script asks for `.AppleSystemUIFont`. Lua's site is not
  reachable from the build container, so Lua comes from its GitHub mirror
  (tag `v5.4.7`, built from `onelua.c`).
- **First bug, found by `sim.c` before any Mac build:** `drawstr` read its
  flags after `luaL_tolstring` had pushed the string, so a one-argument call
  read the string as the flags. Arguments are read first now.
- The screen is cleared lazily, on the first drawing of a frame, with that
  frame's `gfx.clear`; REAPER clears after `gfx.update`, which gives the same
  picture but a black first frame here, since the script sets `gfx.clear`
  inside its loop.
- A click that goes down and up between two frames stays down until a frame
  has seen it; the 30 Hz timer would otherwise drop fast clicks.
- `gfx.showmenu` is modal (`popUpMenuPositioningItem`), and the timer keeps
  firing inside it; `host_frame` returns at once while a frame is running.
- The workflow builds it on a `macos-14` runner, opens it, types `trombone`
  through System Events and takes two screenshots. Artifacts and logs cannot
  be downloaded from the container, so while this was built the screenshots
  were also pushed to a throwaway `ci-screenshots` branch and fetched with
  git. They showed the index and the Trombone page as the harness predicts,
  in San Francisco, with the Mac's key symbols in the footer.
- Not done: signing and notarising (needs an Apple developer account), and
  nothing has been seen on a Retina screen (the runner's display is 1x).

## 6j. 28 December 2026 — Kalibre's twenty themes

Versions 1.2 and 1.3. Kalibre's themes brought up to date, at the musician's wish:
ten new ones and the earlier ones further apart in colour, then Porcelain taken
out, which leaves twenty. Silver Lagoon has Porcelain's place, so every other
theme kept its own place, and is still the one shown where it was chosen.
The theme's record says how (0016).

The pages were brought up to date the same day: the version, the branches
merged since, and the number of themes.

Not tried in REAPER itself yet.

## 6k. 30 December 2026 — an outside review, comparing, favourites

Another service reviewed the app. Its findings held up, and pull request 10 acts
on them.

- **Search** guessed at typos before reading the text, so "mute" opened Flute and
  "arco" Harp (through "arpa"). Now the text comes first (0017). Checked against
  1,326 generated typos: two got worse, "vice" and "strings and bass".
- **The 136 claims** from sources never read in full are marked Pending in the
  window. They are labelled, not verified.
- **Accents** can be typed and pasted. **The Mac build** no longer breaks on a
  branch name with a slash. **CI** runs the themes' suite too, and `tests/all.sh`
  runs everything in parallel.
- **Comparing two instruments** (0018), from cited items only. The review also
  asked for overlapping ranges; the databases don't have them.
- **Favourites and recent pages** (0019).
- **The Mac build had been dead since early November**: GitHub retired `macos-14`,
  and shows such runs as *cancelled*, not failed. It builds on `macos-26` now. A
  cancelled run may also only mean that no Mac was free: read its annotations.

Published on ReaPack as 1.4 on 31 December, before anyone had tried it in REAPER.

Left undone, on purpose: the review's search by intention ("colder strings"), which needs new
cited content and not only code.

## 7. What is not done

- **Never run inside REAPER.** The harness approximates font metrics, so spacing,
  font choice and colour have not been seen. This is the one thing that needs a
  human with REAPER open. Expect to adjust `S()` paddings and the font sizes in
  `initfonts()`.
- Done since: a choice of themes, five of them light (1.1 to 1.3, ADR 0016).
- **The colour scheme has been applied but never seen.** The harness verifies the
  mechanical rules — cool greys, one accent, readable ink — and nothing about
  appearance. The hierarchy on an entry page now rests on weight and lightness
  alone, with no hue to help it, so that is the first thing to look at in REAPER.
- **Folding does not animate.** `gfx` has no timer-driven redraw worth building
  on for this, so a family snaps open. Not worth fixing.
- **HiDPI is written but untested.** `gfx.ext_retina` is read and `SCALE`
  recomputed when it changes; behaviour on a real Retina display is unverified.
- **Belkin's musical examples are not represented.** The craft and character
  entries carry his principles and his repertoire pointers, but his own notated
  examples — the ones with audio on his site — could not be extracted from the
  PDF. The same applies to the Idiomatic Orchestra, whose ~140 numbered figures and
  audio clips are the evidence for much of what it says; the app carries the prose
  conclusions, not the examples.
- **Three sources are still tag-only.** `MOD` (59 items), `FILM` (77) and `OMT` (1)
  rest on search-result summaries. `OMT` is the awkward one: a full *Open Music
  Theory* was supplied and turned out not to contain its orchestration chapter, so
  that citation cannot be upgraded from the material in hand. Run
  `lua5.4 tests/audit-sources.lua` for the live position.
- **Koechlin is unread.** Both Belkin and the Idiomatic Orchestra lean on the
  *Traité de l'orchestration*, and everything credited to Koechlin here comes
  through one of them. The Idiomatic Orchestra notes it has never been translated.
- **Berlioz is read in selection.** The translation consulted omits roughly the
  third of the treatise given to instrument ranges and mechanism. That is the right
  third to lose here, but `BERL` is not complete coverage of Berlioz on any
  instrument, and a full edition (Macdonald's translation and commentary, or the New
  Berlioz Edition vol. 24) would close it.
- **Piston and Adler are still absent.** Belkin names both among his own debts, and
  they are what much of `MOD` is gesturing at. `ACTOR` now covers some of that
  ground but not the systematic instrument-by-instrument treatment.
- **One citation is unresolved.** The String Section entry has an item under
  "Belkin's practical notes" quoting "strings generally balance themselves regardless
  of voicing", tagged `MOD`. Either the words are Belkin's and it needs a page, or
  they are not and the heading is misleading. Resolving it needs the Belkin PDF,
  which was a session upload and is not in the repo.
- Possible additions, in rough order of value: instrument ranges as notated
  pitches (the sources give them as engraved tables the plain-text transcription
  drops); extended-technique entries (sul ponticello, harmonics, col legno,
  flutter tongue), which are currently scattered through instrument pages rather
  than collected, and which Belkin's contrast scale and the new spectrum entry
  would organise well; more of Hugill's repertoire index, which has far more
  scorings than the *Where to Hear These Combinations* entry uses; the omitted composers, if sources can be reached.

---

## 8. Environment facts worth remembering

- Fresh container has **no Lua**; `apt-get install -y lua5.4` works.
- **Egress is blocked** for arbitrary domains. `WebSearch` works; `WebFetch` and
  `curl` to external hosts do not. Check with
  `curl -sS "$HTTPS_PROXY/__agentproxy/status"`.
- GitHub access is via the `mcp__github__*` tools, not the `gh` CLI. Plain `git`
  push over HTTPS worked without needing them.
- The repo's remote is `KallumS/Orchestration-Helper`; the working branch is
  `claude/sharp-hawking-kh7a7a`.
- **PDF extraction needs a workaround.** `poppler-utils` will not install (404
  from the archive) and `pypdf` crashes on import because the system
  `cryptography` wheel panics under pyo3. Block it first —
  `for n in ("cryptography","cryptography.exceptions","Crypto"): sys.modules[n]=None`
  — then `from pypdf import PdfReader` works on an unencrypted file. Split the
  text on `===== PDF PAGE n =====` markers and search a whitespace-normalised
  copy per page, or quotes broken across the PDF's line wraps will not be found.
- **Do not document a command without running it.** A collision-audit one-liner
  written into `CLAUDE.md` during the documentation round turned out to report
  hundreds of false positives, because it did not dedupe keys within an entry. It
  was caught only when a later round actually executed it. It is now
  `tests/audit-aliases.lua`, which is harder to let rot.
- The harness records one entry per **wrapped line**, and section headers are
  drawn upper-cased, so a substring probe for a phrase spanning a line break will
  report a false negative. Two probe results were misread as data problems before
  this was noticed. Cap the output of any dump — accumulating 70 frames of a long
  page prints thousands of lines.
- **Do not reach for an API call you cannot verify.** The disclosure triangle
  was first written as `gfx.triangle`. The REAPER reference is not in the repo,
  so there was no way to confirm it exists on every build; it was rebuilt from
  `gfx.rect`, which this script already depends on everywhere. Costs a few lines
  and removes the risk entirely.
- **A documentation claim about a count is a claim to check.** This round found
  two that were wrong: `CLAUDE.md` listed `WP` among the sources cited by page
  (it has no pages), and §5 of this file said the harness recorded draw
  positions (it did not, until this round added them). Both had been read many
  times without being noticed, because prose about numbers reads as true.
- **Match on declared names, not on shape.** The source audit's first version
  treated any run of capitals as a tag and reported a source called `VIII`, from
  `SIN ch.VIII`. The alias one-liner in §6 failed the same way. When auditing
  data, enumerate the real keys first and match against those.
- **An unverified API call is worth a workaround, and the workaround is worth
  undoing.** The fold marker was built from stacked `gfx.rect` because
  `gfx.triangle` could not be confirmed without the reference. When the reference
  arrived it confirmed the call, and the marker was simplified. Both decisions were
  right; neither should be read as the other having been wrong.
- **Re-verification can confirm rather than correct.** The Belkin round found one
  claim unsupported and set the expectation that a summary-derived claim is probably
  overstated. The Idiomatic Orchestra round checked fourteen and confirmed all
  fourteen. Expect either outcome, and do the check either way.
- **A supplied source may not contain what it is cited for.** The full *Open Music
  Theory* did not include its orchestration chapter — the only chapter `OMT` is
  cited for. Check that the material answers the specific citation before assuming
  a gap is closed.
- **Filenames are not evidence.** A file named
  `...Koechlin_Charles_Traite_de_l_orchestration_Vol_2.html` was a misnamed save of
  Hugill's Woodwind Section page. Open it before believing it.
- **An audit is code and can be wrong in the same way twice.** `audit-sources.lua`
  tested for `p.` or `ch.` and so reported every title-based citation as bare, right
  after being written to stop exactly that kind of mistaken count.
- **Check who owns the words, not just who owns the ideas.** Berlioz's treatise is
  public domain; the translation consulted is not, and reserves all rights. Facts
  and ideas are free to use, a translator's prose is not, and the two can come in
  the same file. That produced editorial rule 6 and a test that fails a long
  quotation on a `BERL`-only item — written to generalise, because the next
  copyrighted translation of an old text will raise the same question.
- **A source's wording will not match across translations, so verify substance.**
  None of the existing Berlioz quotations could be confirmed by string search: the
  app has the 1917 translation Singleton quotes, the new file has a modern one. The
  claims had to be re-read and compared by meaning. Expect this whenever a source
  arrives in a different edition from the one already cited.
- **Disagreement between sources is a finding worth going looking for.** The
  Berlioz/Rimsky-Korsakov split on doubling violins in octaves is the single most
  useful thing the treatise added, and it only appeared because the new source was
  read against what the app already claimed rather than only for new material.
- **Write the enforcement down, not just the decision.** Giving every ADR an
  *Enforcement* field sorted the twelve decisions by how exposed they are, which no
  amount of prose about the decisions themselves would have done. It also made one
  thing plain that had been implicit for four rounds: the frame pipeline order (ADR
  0008) is the most reversible-by-accident decision in the project, because the
  harness stubs `gfx.rect` and so cannot see the bug that reordering causes.
- **Two numbers can both be right and still read as a contradiction.** §3 said the
  API reference has "243 `gfx.` matches"; ADR 0001 said 59 entries. Both are correct
  — 243 occurrences of the string, 59 distinct functions. Stated explicitly now,
  because the next reader would reasonably assume one was stale.

## 2026-11-10 - Ableton Live device

The user is switching to Ableton and asked for each REAPER project as Max for Live, one branch per repository (branch `ableton`). `ableton/` runs the script unchanged on Middaw's Lua with REAPER's gfx and reaper tables supplied (`ableton/kit/lua_device.js`). Middaw's Lua had no `package.config`, which the script reads for the path separator; the host supplies it. Four tests in Node, and `ableton/window.png`. Not done: opening it in Live.

Later the same day the user asked for the docs to be brought up to date and a current picture in each repository. `ableton/window.png` is now drawn at Retina's 2x with text measured as Arial measures it, and `node ableton/window.js` redraws it from the repository (it was a scratch script), showing "trom" typed into the search. The root README shows it under the Ableton paragraph, and CLAUDE.md has a section on the device: building, testing, the picture, the shared kit.

## 2026-11-11 - Live's colours

The user asked for the Ableton versions to look like Ableton, using the Ableton-inspired scheme tried before, and whether the generators could be MIDI Tools in Live's Generate and Transform panels.

- **Colours**: the scheme is Starting Blocks' Live 8 theme of 18 September (commit 2765b0a3, found in its history, not on any branch), now `ableton/kit/palette.js`. Two changes to it for 7:1 words: the chrome a step darker (#3E3E3E) and light buttons with dark ink. The window's own colours are translated as it draws (`Palette.tone`), so the script is unchanged. AutoCC paints its window in its ink colour, which made it near-black at first; the ink is #1A1A1A now, dark enough for words on a button and light enough to be a ground.
- `kit/test/palette_suite.js`: every word 7:1 on every surface, edges 3:1, the greys neutral, the house scheme translated without losing a contrast. Each rule was broken on purpose; the yellow-shade rule was missed at first (the check only asked that the shade was lighter) and now asks that it is amber.
- Not done: opening it in Live.

## 2026-12-31 - The Ableton kit: changes are whole

The shared kit (`ableton/kit/`) was brought level with Midi Variator's, where the reasons are recorded (its decision 0019, "In Live too, a change is whole"). A change to the Live set is now checked and, if Live refuses part of it, all taken back. Writing into the open clip leaves muted notes and notes outside the loop alone.

- This device does not use the changed files, so its bundle is the same; the copy keeps the kit alike everywhere.
- Not opened in Live: tested in Node on a stand-in for Max and Live.

## 2026-12-31 - The Ableton device brought to 1.4

`main` merged into `ableton`: the device has the search that reads the text, comparing two instruments, favourites and recent pages, and the review's fixes. The Mac app's job asks for macos-26 here too; GitHub no longer has macos-14, so it had stopped starting on this branch.

- The themes' file is left out on purpose (ADR 0020, which was 0016 on this branch).
- New device tests: comparing, a favourite kept with the set, and no Theme in the Options menu.
- Command and Ctrl shortcuts don't reach the script in Live, `⌘D` for favourites among them. That was so before; the buttons work.
- Not opened in Live.
- The picture was made with sharp, as this Mac has no Chromium for Playwright.
