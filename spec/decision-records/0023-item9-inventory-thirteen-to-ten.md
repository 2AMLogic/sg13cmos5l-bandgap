# 0023: Item 9 narrows from 13 entries to 10 on the merged tree, not 11 to 9

- **Status**: ratified, effective when the PR for issue #126 merges
- **Supersedes**: the inventory figures and the deleted-template enumeration
  in decision record [`0017`](0017-shared-deck-fixtures.md) Decision §1 (its
  "11 → 9 … two … and nothing else"). On the tree 0017 landed on, item 9
  narrows from **13** entries to **10** by deleting **three** duplicate
  templates, the third being `closed-loop-psrr-op`'s. Nothing else in §1 or
  anywhere else in 0017 is affected, and 0017 is not rewritten
  (`TEMPLATE.md`: "Do not rewrite a ratified record; supersede it") and keeps
  its own status line.
- **Date**: 2026-12-05
- **Decided by**: Loom Builder agent, issue #126
- **Numbering note**: `0023` checked free at branch time (2026-12-05): the
  highest record on `main` is `0022`, and the only open PR then adding a
  decision record (#95) adds `0015-item1-netlist-freshness-gate.md`.
  `0003`–`0005` are sibling-repo record numbers and are not reused (as in
  0019's numbering note).

## Context

0017 states the item-9 inventory narrowing three times, in two figure sets.
Measured against `main` at `c47a03f` (2026-12-05):

```console
$ grep -n -E 'entries to [0-9]+|carries 10 entries' spec/decision-records/0017-shared-deck-fixtures.md
69:   inventoried `*.cir.tmpl`; item 9 narrows from 11 entries to 9 by deleting
84:   so item 9 narrows from 13 entries to 10 and three fixtures serve all six
110:- T1 item 9's inventory carries 10 entries instead of the merged tree's 13
```

§1 of the Decision section is the operative statement — the paragraph a
citation of 0017's decision resolves to — and it closes with a completeness
claim ("two byte-identical duplicate files and nothing else"). It names only
`sim/closed-loop-iq/deck.cir.tmpl` and
`sim/closed-loop-vref-pvt-boxtc/deck.cir.tmpl` as deleted. §3 and the
Consequences section carry 13 → 10.

Both figure sets were true of the tree each described. §1's is the
`origin/main` 0017 was drafted against, before PR #98 (issue #93) merged;
#98 added `closed-loop-psrr-op`'s deck template and request to the inventory
while 0017 was in review, and §3 absorbed that bench by the same rule. The
merge that landed 0017 (PR #111) therefore deleted three templates, not two:

```console
$ count() { python3 -c 'import json,sys; print(len(json.load(sys.stdin)["testbenches"]))'; }
$ git show b31c28c^1:attest/item9.json | count      # main just before #98 merged
11
$ git ls-tree --name-only b31c28c^1 sim/ | grep -c closed-loop-psrr-op
0
$ git show f3930a4^1:attest/item9.json | count      # main just before #111 merged
13
$ count < attest/item9.json                          # this tree
10
$ git diff --name-status f3930a4^1 f3930a4 -- 'sim/*/deck.cir.tmpl' | grep '^D'
D	sim/closed-loop-iq/deck.cir.tmpl
D	sim/closed-loop-psrr-op/deck.cir.tmpl
D	sim/closed-loop-vref-pvt-boxtc/deck.cir.tmpl
```

On the pre-#98 tree the two templates §1 names are present and
`closed-loop-psrr-op` does not exist, so §1's enumeration is complete for
that tree. It is not for the merged one. The three removals above are the
inventory's whole difference across that merge — nothing was added — and
each deleted template's card body was identical to the fixture its bench now
names, so on the merged tree §1's "and nothing else" is false: a third
template, `sim/closed-loop-psrr-op/deck.cir.tmpl`, was also deleted. 0017's
Consequences section already records the drafted state ("on the pre-#98 tree
this record read 9 instead of 11"), but not at §1's own site.

Nothing downstream reads the wrong figure: `attest/item9.json` carries 10,
`attest/README.md` states 10 independently, and no bound, row, criterion,
status or grade depends on the count. The error is in descriptive prose
only.

## Decision

Read 0017 §1 with the merged-tree figures: item 9 narrows from **13** entries
to **10** by deleting **three** duplicate templates —
`sim/closed-loop-iq/deck.cir.tmpl`,
`sim/closed-loop-psrr-op/deck.cir.tmpl` and
`sim/closed-loop-vref-pvt-boxtc/deck.cir.tmpl` — and nothing else. §1's
"11 → 9 … two … and nothing else" is the pre-#98 drafted scope, the
`origin/main` 0017 was written against, and is superseded by this record.
0017's text — §1 and its status line included — is left exactly as recorded.

## Alternatives considered

- **Restate or annotate 0017 §1 in place.** Rejected: 0017 is
  `Status: ratified`, and the convention is absolute — `spec/README.md`:
  "a ratified record is superseded, never rewritten"; `TEMPLATE.md`: "Do not
  rewrite a ratified record; supersede it". 0017 applies the same rule to its
  own amendments ("Neither record's text is rewritten").
- **Let the erratum stand, since §3 and the Consequences section already
  carry the merged-tree figures and the drafted-scope note.** Rejected: §1
  is the paragraph a citation of 0017's decision resolves to, and its "and
  nothing else" is false on the merged tree, so a reader who does not read
  on to §3 is misled. The same defect class in 0011 §5 was corrected by
  supersession (issue #108, landed as 0019).
- **A checker that compares a decision record's stated figures with the
  tree.** Rejected: the figures are prose in a superseded-never-rewritten
  corpus, with no mechanical source of truth to diff against.

## Consequences

- 0017 §1 is read with 13 → 10 and three deleted templates in place of its
  drafted 11 → 9 and two; `closed-loop-psrr-op` is named beside
  `closed-loop-iq` and `closed-loop-vref-pvt-boxtc`. No other sentence of
  0017 changes — §3 and the Consequences section already carry the
  merged-tree figures — and its status line is untouched, the same treatment
  0019 gives 0011 and 0014 §3 gives 0013.
- No manifest, evidence, attestation or bench artifact changes:
  `attest/item9.json` keeps its 10 entries, and nothing under `attest/`
  pins any file under `spec/decision-records/`, so no evidence record is
  regenerated.
