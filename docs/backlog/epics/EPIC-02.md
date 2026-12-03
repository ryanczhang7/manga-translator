---
id: EPIC-02
title: A chapter goes in and a chapter comes out
status: todo
stories: [MT-004, MT-005, MT-006, MT-064, MT-157, MT-163, MT-164, MT-165, MT-169, MT-170, MT-171, MT-172, MT-174, MT-175, MT-176, MT-177, MT-178]
---

## Goal

The walking skeleton, end to end: the user points the app at a folder of page
scans, it reads them in filename order, records the chapter as a resumable
project, walks every page emitting progress, and writes a sibling output folder
with the same filenames in the same order. No detection, no translation, no
typesetting — the pages come out unchanged. What exists at the end of this epic
is the *spine* every later stage plugs into.

## Why now

Brief section 3 steps 1, 2 and 5 are this epic, and every later story needs
somewhere to put its output. Building the spine first means detection,
translation and typesetting each arrive as one stage in a pipeline that already
runs, reports and resumes — rather than each inventing its own orchestration.

Resumability in particular cannot be retrofitted cheaply, and it is not
decoration: a 20-page run costs real money (`architecture.md` D6, D7), so a
crash on page 18 must not re-buy pages 1–17.

## Done when

The user can point the app at a folder of 20 scans and get a sibling folder of
20 identically named files, with per-page progress reported while it happens;
killing the process halfway and starting again resumes rather than restarting;
and replacing one input scan invalidates only that page.

## Stories

- **MT-004** — intake: a folder becomes an ordered page list; filename order;
  `.png`/`.jpg` only; the input folder is never written to.
- **MT-005** — the project store: create, reopen, resume, and per-page
  invalidation on content change.
- **MT-006** — the pipeline: stages run per page, a typed progress event stream
  comes out, the sibling output folder is written atomically per page, and a
  headless CLI entry point makes the three stories above something the user can
  actually run.
- **MT-064** — MT-006's whole-run headless check (AC-9, mechanism 1) holds in
  any test order: the run moves into a fresh interpreter, because pytest-qt's
  application outlives `tests/ui`. Filed 2026-10-01 from MT-062's GATES; the
  subprocess approach is the user's decision.
- **MT-157** — an upgrade of an older project file that fails part way leaves
  the file at its old version and openable: the whole migration chain is one
  transaction. Filed 2026-11-10 from MT-146's diff review.
- **MT-163** — re-running `mangatl-run` after a scan is replaced re-processes
  that page and only that page: the CLI's resume path calls
  `refresh_from_source`. Filed 2026-11-25 by the EPIC-02 mutation audit
  (`docs/wiki/audits/EPIC-02-2026-11-25.md`, Decided 5).
- **MT-164** — three store and intake guards that are correct today and that
  no test pins (the audit's survivors S1, S2, S3). Tests only.
- **MT-165** — a second `mangatl-run` on a finished chapter runs no stage
  again, and the CLI test can see it. Filed by the same audit.
- **MT-169** — a change anywhere in a full-size scan changes the hash intake
  records for it: no test hashed a file larger than a few hundred bytes, so a
  prefix-only hash survived. Filed 2026-11-30 by the EPIC-02 mutation audit
  (`docs/wiki/audits/EPIC-02-2026-11-30.md`, Decided 3). Tests only.
- **MT-170** — two project-file guards that no test pins: opening a current
  project writes nothing to it, and creating one reuses an empty `.mtproj`
  folder. Same audit, Decided 4 and 5. Tests only.
- **MT-171** — the two race-only refusals on `mangatl-run`'s resume path are
  each reached by a test, which carries out the user's MT-163 PO-7 decision.
  Same audit, Decided 6. Tests only.
- **MT-172** — `mangatl-run` refuses a folder holding an undecodable scan in
  one line naming the file, on a first run and on a re-run. Filed 2026-12-02
  by the EPIC-02 mutation audit (`docs/wiki/audits/EPIC-02-2026-12-02.md`).
  Tests only.
- **MT-174** — the undecodable-scan refusal ends in fixed words,
  `cannot decode page <filename>: not a readable image`, and no longer in
  Pillow's text with a memory address. Filed 2026-12-02 from MT-172's PO-2;
  the wording is the user's decision.
- **MT-175** — `mangatl-run` refuses a scan it cannot open in one line,
  instead of a traceback. Filed 2026-12-02 from MT-172's diff review.
- **MT-176** — `mangatl-run` refuses a scan whose header declares an image
  larger than Pillow will decode (`DecompressionBombError`, not an `OSError`)
  in one line, instead of a traceback. Filed 2026-12-03 from MT-175's PO-4,
  at the user's decision; after MT-175.
- **MT-177** — `mangatl-run` refuses a scan that turns unreadable after
  intake and before the bake in one line, instead of a traceback, and leaves
  a previous output folder as it was. Filed 2026-12-03 from MT-175's diff
  review (PR #192); after MT-175. The wording and the output-folder decision
  are the user's, 2026-12-03.
- **MT-178** — `mangatl-run` refuses an output folder it cannot empty or
  write in one line, instead of a traceback: a baked page another program
  holds open, a page that cannot be written, a file where the folder should
  be. Filed 2026-12-03 from MT-177's PO-4, at the user's decision; after
  MT-177. The wording, and that nothing more is promised about the folder,
  are the user's, 2026-12-03.

## Amendment, 2026-09-15 — the done-when had no entry point

Caught by the PLANNED → RED check on MT-006. The goal and the done-when above
both promise that *"the user points the app at a folder"*, but MT-004, MT-005
and MT-006 as written build only library code: `src/mangatl/app.py` opens a
`MainWindow` and takes no path, and MT-006's own `## Out of scope` defers the
wiring to **MT-015**, which is in `EPIC-05`. So this epic could not satisfy its
own done-when, and would have closed green over a skeleton that does not walk.

Put to the user before MT-006 left PLANNED, and decided by them: **MT-006 gains
a headless CLI entry point** (`mangatl-run <folder>`), recorded as that story's
**AC-10** and **PO-1**. A CLI rather than a window, because it satisfies MT-006's
AC-9 headless boundary instead of fighting it and takes nothing from MT-015's
workspace scope.

Unchanged by this: *"killing the process halfway and starting again resumes"* is
delivered by MT-006's AC-4 composed with AC-5, and MT-006's PO-6 requires a test
of the composition rather than of each half alone.

## Deliberately not in this epic

Anything that looks at what is *on* the page. No detection, no OCR, no
translation, no cleaning, no typesetting, no UI beyond whatever MT-006 needs to
prove the event stream is drivable headlessly. Archive formats (CBZ, PDF) are a
brief non-goal and never enter this epic or any other.
