# 0017 — Search reads the text before it guesses at a typo

**Status:** Accepted

## Context

Typo tolerance allowed two edits on any query of four letters, and the entries'
text was searched only if that found nothing. Short musical words are two edits
from some instrument: "mute" opened Flute, and "arco", "warm" and "dark" opened
Harp (through its alias "arpa"). When the text was reached, every hit scored the
same and sorted by name, so "trill" opened Alexandre Desplat.

## Decision

Names first; then the text, ranked by where the words are (heading, item label,
fact or summary, detail) and how often, composers after instruments and topics;
then typos. A name one typo away still wins when the words as typed appear nowhere
in the text. A match found in the text says where on its page.

Synonyms are translations and abbreviations only.

## Consequences

- A misspelling that is itself a word in the text finds the text: "vice" no longer
  opens Solo Voice.
- Moods the data doesn't discuss still find little. Mapping "colder" to a technique
  is a musical claim, and needs a cited entry (0004), not a synonym.
- Matching is by crude stems, so it is English only.

## Enforcement

`tests/run.lua search`: queries with their expected page, and queries with the
page they must not open.
