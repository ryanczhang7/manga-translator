# EPIC-13 line 7: the live run of the benchmark chapter (2026-12-07), and the user's review (2026-12-08)

*Recorded by the orchestrator. The run was made at the user's request ("you do it", 2026-12-07) after every EPIC-13 story closed and MT-167 was closed unbuilt. The review is the user's, quoted.*

## The run

- Copy: `D:\bench\blackjack-v1-ep01-epic13\` — the 56 held-out pages p003-p058, copied from `D:\bench\blackjack-v1-ep01\`; truth `blackjack-v1-ep01-epic13.truth.json`, byte-identical to `blackjack-v1-ep01-A.truth.json` (`bench.truth`: `ok: 56 pages, 264 regions`).
- Command, at `9932b6e`: `uv run --no-sync mangatl-run --sync --models packaging/models D:/bench/blackjack-v1-ep01-epic13` (Gemini, the shipped default context mode, glossary and consistency passes included). Exit 0: `Consistency pass: 3 lines corrected, 0 reviewed lines left alone`; `56 pages written to D:\bench\blackjack-v1-ep01-epic13_en; 1 regions left empty; 259 lines unreviewed; 0 pages not cleaned`.
- Bench: `uv run --no-sync python -m mangatl.bench D:/bench/blackjack-v1-ep01-epic13`. Whole output and run log kept in `D:\bench\review\epic13-live\` (`bench.txt`, `run.out`).

```
S1b chapter acceptance      93.2%  accepted 246 / ground truth 264   <- headline
S1a translation acceptance  94.6%  accepted 246 / proposed 260
recall                      93.2%  matched 246 / ground truth 264
spurious                    14
left as art                 26
slips (identical English, different Japanese)  0
residual ink  worst 0.6467 / max 0.0100
S2 FAIL: recall, residual ink
S5 chapter cost  $0.7163  48 priced calls
```

Against MT-108's runs of the same chapter (`docs/wiki/audits/MT-108-context-mode.md`): matched 244 -> 246, spurious 82 -> 14, cost $0.61-0.68 -> $0.7163, same 48 priced calls. S1b counts every proposed line as accepted: none was reviewed in the app when the bench ran.

Bench page numbers are 0-based ordinals: page N is file p(N+3). Regions over the residual-ink limit: p008 r0 0.1989, r1 0.0378; p011 r0 0.6467; p012 r3 0.0259; p016 r0 0.0140; p021 r4 0.0124; p055 r5 0.0355. Missed truth regions (18): p004 r0; p011 r1, r6; p016 r1; p023 r7; p034 r0, r1; p035 r0, r1; p038 r1; p040 r3; p041 r1; p045 r6, r7; p053 r2, r3, r4; p058 r0.

## The user's review (2026-12-08, of the baked pages in `blackjack-v1-ep01-epic13_en`), verbatim

> on p012 i see the japanese text not fully erased, and the english text getting much less space because of it. that is a connected double bubble example as well. same exact thing on p016. on 017, theres two text bubbles where the text is very small relative to the bubble, both of them are where a character is saying ouuuccchhhh. on p018, in the bottom right, text is extremely small despite having more space, and in the bottom left another connected double bubble, but its the left bubble that has japanese text not fully erased, while the right bubble is not utilizing its full space and is small. on p020, the beep beep beep bubble, the original japanese text is not fully erased and the replacement English is shoved into a small corner, which also doesnt reflect the intensity of the original japanese. on p027, a connected double bubble has the japanese fully erased, but the english doesnt use its full space. on p034 and p035, at some point we will want to have that translated but they can be left for later. p053 has english very small not taking its full space, not a connected double bubble. p054 and p056 as well. theres a few more bubbles with the english not utilizing space well, but not as concerning

## Reading the review against the line and the bench (orchestrator, not yet confirmed by the user)

- Line 7 asks for no balloon translated twice, no art text typeset over, no line in a neighbour's balloon. The review reports none of the three; the bench's slip count is 0. Whether the user found none, or looked for other things, is to be confirmed.
- Two defect clusters the review names, outside line 7's three:
  1. **Japanese not fully erased, and the English squeezed into what is left** — p012 and p016 (connected double balloons), p018 bottom-left (left half of a connected double balloon), p020 ("beep beep beep"). The bench flags p012 r3 (0.0259) and p016 r0 (0.0140) over the limit; it does **not** flag p018 or p020, so the residual-ink metric misses at least two of the four.
  2. **English set much smaller than its balloon allows** — p017 (two "ouch" balloons), p018 bottom-right and bottom-left's right half, p027 (connected double balloon, fully erased), p053, p054, p056, and "a few more", less concerning.
- Also named: p020's English does not carry the Japanese's intensity; p034 and p035 (bench: four missed truth regions there) are wanted translated later, not now.

## Line 7: verdict

**`met`** (the user, 2026-12-08). Asked whether the review found any balloon translated twice, any art text typeset over, or any line in a neighbour's balloon, the user answered: *"i didnt see any of those three"*. The bench agrees on the third: `slips (identical English, different Japanese)  0`. The two defect clusters above are outside line 7 and are filed as stories (2026-12-08).
