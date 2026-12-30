# 0018 — A comparison is assembled from cited items, not written

**Status:** Accepted

## Context

Comparing two instruments was the next feature asked for: ranges, registers,
strength, blend, doublings, balance. Prose for some 500 pairs could not be cited,
and most instruments' ranges are in none of the sources read.

## Decision

`together()` collects the items that name both instruments, from their two pages
and the pages about combining, under the headings they already have. Names are
matched longest first (`NAMES`). The same advice met on two pages is shown once;
"Use sparingly" stays apart and comes last. `strength()` applies the balance ratio
(`ratio` in the data, from *The Idiomatic Orchestra*). Facts and summaries stand
side by side.

`ratio` is set only where that source gives a number: string sections 2, flute,
oboe, clarinet and bassoon 1, horn 2, trumpet, trombone and tuba 4. The special
woodwinds, cornet, percussion, harp and piano have none, because the sources say
they don't fit it or don't mention them.

## Consequences

- A pair no source names says so, and says that isn't advice against it.
- No range overlap, and no drawn ranges, until a source with ranges is supplied.
- An item is found by its wording, so a new abbreviation in a label has to be
  added to `NAMES`.

## Enforcement

`tests/run.lua compare`.
