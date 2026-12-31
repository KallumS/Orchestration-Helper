# Architecture decision records

One file per decision that would be expensive to reverse, or that someone would
otherwise undo by accident because the reason is not visible in the code.

These are **not** a changelog. `docs/SESSION-LOG.md` is the narrative — what happened,
in order, with the bugs and the dead ends. An ADR answers a narrower question: *why is
it like this, and what did we give up?* If a decision could be reversed in an
afternoon with no consequences, it does not need a record.

## Format

Each record is `NNNN-short-title.md` and carries:

- **Status** — Accepted, Superseded by NNNN, or Reversed.
- **Date** — when the decision was taken, not when the file was written.
- **Context** — the forces in play. What made this a decision rather than a default.
- **Decision** — what was chosen, stated so it can be checked against the code.
- **Consequences** — what this costs, and what it rules out. The important half.
- **Enforcement** — how the codebase stops the decision being undone silently, where
  that is possible. Several of these are checked by `tests/run.lua`.

## The records

| | Decision | Status |
| --- | --- | --- |
| [0001](0001-gfx-only.md) | `gfx` only, no ReaImGui or extensions | Accepted |
| [0002](0002-data-separate-from-code.md) | Data files separate from the renderer | Accepted |
| [0003](0003-two-databases-merged-at-load.md) | Two databases, merged at load, composers optional | Accepted |
| [0004](0004-consensus-only.md) | Consensus only, with a "Use sparingly" escape hatch | Accepted |
| [0005](0005-citation-precision-per-source.md) | Cite at the precision the evidence supports | Accepted |
| [0006](0006-disagreement-is-content.md) | Record disagreement rather than resolving it | Accepted |
| [0007](0007-paraphrase-copyrighted-translations.md) | Paraphrase copyrighted translations of public-domain texts | Accepted |
| [0008](0008-frame-pipeline-order.md) | Body drawn before the opaque strips | Accepted |
| [0009](0009-scroll-clamping-in-one-place.md) | Scroll clamped only in `draw_body` | Accepted |
| [0010](0010-index-folds-closed-by-default.md) | Index folds, closed by default, persisted by name | Accepted |
| [0011](0011-shared-colour-scheme.md) | Colour scheme shared with Starting Blocks | Accepted |
| [0012](0012-headless-harness.md) | A headless harness instead of manual testing in REAPER | Accepted |
| [0013](0013-window-text-follows-apples-writing-guidelines.md) | The window's text follows Apple's writing guidelines | Accepted |
| [0014](0014-apples-hig-foundations.md) | Apple's HIG Foundations are the standard for the window | Accepted |
| [0015](0015-mac-app-around-the-unchanged-script.md) | The Mac app runs the unchanged script | Accepted |
| [0016](0016-the-window-in-eleven-themes.md) | The window in eleven themes, what changes fades, and no bar under a chosen button | Accepted |
| [0017](0017-text-before-typos.md) | Search reads the text before it guesses at a typo | Accepted |
| [0018](0018-comparing-from-the-cited-items.md) | A comparison is assembled from cited items, not written | Accepted |
| [0019](0019-favourites-and-recent.md) | Favourites are chosen, recent pages are the ones stopped at | Accepted |
| [0020](0020-an-ableton-device-that-runs-the-script-on-middaw-s-lua.md) | An Ableton device that runs the script on Middaw's Lua | Accepted |
