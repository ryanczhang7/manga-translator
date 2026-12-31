---
description: Move one story forward by exactly one phase
model: opus
argument-hint: <story-id>
allowed-tools: Bash(bash scripts/phase.sh:*), Bash(bash scripts/gates.sh:*), Bash(bash scripts/attest.sh check:*), Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*), Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(bash scripts/check-boundaries.sh:*), Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*), Bash(bash scripts/ci-local.sh:*), Bash(bash scripts/task.sh:*), Bash(bash scripts/story.sh:*), Bash(bash scripts/run-status.sh:*), Bash(bash scripts/procedure.sh:*), Bash(git:*), Read, Grep, Glob, Edit, Write, Task
---

Story: $ARGUMENTS[0]

Current harness state:
!`bash scripts/phase.sh show`

The procedure for the phase this story is in:
!`bash scripts/procedure.sh $ARGUMENTS[0]`
