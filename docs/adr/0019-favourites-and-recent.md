# 0019 — Favourites are chosen, recent pages are the ones stopped at

**Status:** Accepted

## Context

A composer goes back to the same few pages all session. Search shows a page for
every letter typed, so "every page shown" is no record of where anyone went.

## Decision

Two lists on the index, above the families, each absent while empty. **Favourites**
are added and removed by hand (the button on a page, or Ctrl/Cmd+D). **Recent** is
the last eight pages left open for two seconds, and has a Clear Recent button. Pages
are recorded, not the words typed. A favourite isn't repeated under Recent.

Both are tab-separated ids in `ExtState` (`favourites`, `recent`); a comparison is
`id/id`, sorted, so either order is one page.

## Consequences

- An entry's id is now in people's settings. Renaming one drops it from their lists.
- An id that isn't found is kept and not shown: the composers file is optional (0003).
- The index of a first run is unchanged (0010); a used one is taller.

## Enforcement

`tests/run.lua saved`.
