---
name: autometta-oracle
description: >-
  Author the frozen contract test (the oracle) for an Autometta stage card
  before the card is queued. Freeze one case per criterion and testable
  constraint, prove red on the base, and record the digest and failing
  assertion on the card. Use whenever a card's Contract test section is about to be filled,
  or the operator says "write the contract test", "freeze the oracle",
  "digest for card NN", "assertions for this card", or asks why a card has
  no digest. Orchestrator seat only: the worker never authors or edits its
  own card's frozen block. Not for interviewing or reviewing the whole card
  (autometta-card-review) or planning a batch (autometta-run-design).
---

# Authoring the oracle

The oracle is the executable form of a card's acceptance criteria
(`docs/dispatch-contract.md`, "Contract tests"). The orchestrator writes it
before any implementation exists and freezes it by digest. In the era when
the template told the worker to write it (cards 101 to 134), 43 per cent of
cards landed clean on attempt 1; since the orchestrator has owned it (card
135 onward), 13 of 15. `autometta first-attempts <repo>` recomputes the
rate.

## Does the card earn one?

Any stage with executable acceptance does. A prose-only, throwaway or
exploratory card leaves the section as `None` and says why in its
Surfacing concern. Decide this first.

## Keep proof proportional

The card's [route](../autometta-card-review/SKILL.md#choose-the-route-first)
sets how much proof it needs. A small card stops at one frozen test, its
base red and one positive control.

Until 14 January 2027,
[Lighter preparation](../autometta-card-review/SKILL.md#lighter-preparation-on-trial-to-14-january-2027)
applies wherever this skill asks for more: no frozen wording test for a
prose-only card, one altered stand-in per negative or control case, proof
run in series through the host's queue, and `card-test` once on the final
commit.

Use the shared preparation allowance in `autometta-card-review`; this skill
gets no separate budget. A larger test, reference implementation, code map
or conventions survey needs a named risk on the card first. Describe which
wrong result the extra preparation could catch.
If proving the test requires doing most of the worker's job, stop and use a
bounded implementation attempt with explicit evidence obligations, or split the
card. Apply an already authorised exception without asking again.

Frozen assertions remain orchestrator-owned. The recorded standard recovery
policy permits a demonstrated harness/oracle correction without another
approval only when approved criteria, thresholds, coverage and independent
evidence stay unchanged. Preserve old/new digests, reproduce against the
production representation (not only a visually similar prototype), and test
positive and negative cases before requeue. Changes to what counts as success
require explicit operator approval.

Under an explicitly authorised coverage exception, freeze the validated core and name the uncovered outcomes
and supplemental worker/verifier evidence separately. A defective check must be
labelled diagnostic or excluded, never passed. The independent verifier must
validate supplemental measurements and their raw evidence; missing evidence
cannot earn overall PASS. Do not weaken historical frozen tests or invent an
exemption for a card with executable acceptance.

## Procedure

1. **Read the whole card**, every Re-brief and amendment included. Card
   113's oracle contradicted an amendment its author had not read.
   Query earlier walls on the same subject:
   `scripts/facts-query.sh --predicate failed-criterion`.

2. **Seat and command per criterion.** Before writing code, name for each
   criterion the seat that judges it (Codex workspace-write sandbox, Claude
   CLI, SDK verifier) and the command that produces its evidence
   (`docs/lessons.md`, gotcha 16). A criterion with no command is a manual
   gate: send it back to the card or to the operator. Confirm the seat can
   run the command at all: network, GUI, writes outside the worktree,
   waiting on a background batch.

3. **One test file, one seam.** Prefer an existing `scripts/*-smoke.sh`, or
   a new one beside it; choose the highest seam that still fails for the
   right reason. One test file per card, because a card records one digest
   (card 101 named two and failed card 152). If a reused smoke carries an
   `AUTOMETTA-CONTRACT-NONE` line, remove it in the same commit: the gate
   rejects a file carrying both markers.

   If approved behaviour contradicts an assertion frozen by an earlier
   card, follow [Superseding frozen assertions](#superseding-frozen-assertions).

4. **Write the frozen block.** The BEGIN marker names the card
   (`card=stage-cards/NN-slug.md`, or `docs/stages/...` in repos that use
   that layout). Rules:
   - **Everything that decides the verdict goes inside the markers**:
     assertions, assertion helpers, and the fixture builders whose content
     the assertions depend on. Only paths, `fail()`, temp-dir setup, `@MainActor`
     for XCTest and the final PASS line stay outside. A helper outside the block can be
     weakened without moving the digest.
   - Judge a wrong version of an async XCTest contract by its verdict alone,
     regardless of how many cases or assertions fail. On Swift 6.4 with Xcode
     27.0 beta 5 we saw correct verdicts despite missing failures in the
     count, so check again after a toolchain change.
     When the count matters, put `@MainActor` on the class above the frozen
     markers, a permitted exception because the annotation decides no verdict.
   - **A smoke that writes marker text must not contain the markers
     literally**: assemble them (`"AUTOMETTA-CONTRACT-""BEGIN"`), or the
     gate sees two blocks.
   - Expected values come from the card or a literal, never recomputed the
     way the implementation would compute them.
   - Every assertion tests a non-empty value (card 132's vacuous check).
   - Every "do not change X" constraint gets a regression assertion (card
     148 had none and failed on it).
   - Each case exercises the surface named by its criterion or constraint.
   - For each “never” or “does not” constraint, list every level or state
     it covers and freeze a case that measures each one. Record any
     uncovered level or state as a gap on the card.
   - For each input a criterion reads, list every kind of value from the
     schema and a real record, including each enum value, absence, and each
     class and its boundaries for an open range. Treat a new position or a
     repeated value as a kind in its own right. Give each kind a frozen case
     or a verifier probe named on the card.
   - For each negative assertion such as “does not contain X” or “never X”,
     check whether a later positive case requires X on any of the same rows.
     Prove the later case reachable in the base red's environment or record
     on the card why the two cases can both pass. Cat-herdr card 44 forbade
     the repo name in every child row and then required it in one.
   - If the card states its grammar in a table, freeze one assertion per row.
   - For a case that captures replay or animation frames, bind each frame
     to a measured playback position. Record the observed round and cycle
     at capture and defer expensive decoding until after capture.
   - For a refusal test that expects a worktree to be left alone, compare
     worktree status before and after refusal. Include a control in which
     the status changes.
   - For a checker (a lint, a gate), assert precision as well as recall:
     each bad fixture trips exactly one check, and a good fixture trips
     none.
   - When a report supplies the wording that triggered a fault, freeze it
     verbatim as the negative case alongside a real accepted example.
   - For a constraint that one path never affects another, name the paths
     allowed to carry out the work and inject a delay and then a failure
     into each command on those paths. Assert that the protected outputs
     equal those of an uninjected control.
   - Before freezing a banned-word pattern, grep the card's own enums,
     names and literals against it. Resolve any hit by narrowing the pattern
     or specifying where the literal may live.
   - Validate representative fixture records against the production schema
     or with the existing writer before freezing. An early base red can
     conceal a fixture that no implementation could accept.
   - If a frozen TypeScript test probes a future export, type-check it before
     freezing with the export absent and again with a small, directly callable
     stand-in. Keep the uncertainty in the test's lookup so production code
     needs no workaround.
   - Calibrate a numeric band on the reference at the precision, seeds and
     units received by the tested interface before freezing it.
   - For a retention window or age limit, date the fixture relative to the
     run or control the clock the code reads. A fixed date ages out.
   - A frozen case depends on no file outside the repository. A sibling
     checkout is absent from the card-test replay copy.
   - A fake process opener covers every production launch form (script,
     module, installed command) and fails closed on anything else. For each
     form, show that the matching launch passes and a wrong one fails.
   - For a snapshot that compares file identity (such as inode and mtime),
     first prove a fixture-only round trip that restores the originals by
     rename, with a same-byte replacement as the control that must fail.
   - For a case asserting that a directory is untouched, first run an empty
     program through the same loader in the same child environment, because
     the loader may write a cache. Show that a deliberate extra write fails.
   - Output is terse: one `FAIL: <<card>>: <<reason>>` line, non-zero exit.
   - Portable to this machine: BSD `sed` does not expand `\n` in a
     replacement; on macOS `mktemp -d` lives under `/var`, which git
     reports as `/private/var`.

   For cases that drive a browser, see [Browser cases](#browser-cases).
   For cases that measure time, see [Timed cases](#timed-cases).
   For cases that take values from a reference build, see
   [Reference builds](#reference-builds).

5. **Prove red on the base.** Run the literal test command on the pinned
   base revision before any implementation. Record the command and base SHA,
   the actual red (exit status, first failing assertion and observed reason),
   and any environment gap as distinct evidence. A test that passes on the
   base tests nothing. A missing module or another environment gap that stops
   the test is a baseline finding. Record it on the card as unchanged-from-base
   and keep it separate from the intended product assertion.

   For each fixture that drives a real script, record a witness for each case
   showing that execution reached the path the assertion measures. Cite the
   production output or state that demonstrates reachability, or identify a
   separate navigation or control probe and record its command and observed
   result. When an earlier red prevents later cases from running, collect those
   witnesses separately. Keep the witnesses with the oracle proof evidence.

   Run each control or negative case against a stub that skips the gate it
   guards, and confirm that the case goes red there. The base red alone
   cannot establish this.

6. **Prove each case can pass.** Every frozen case must have passed once
   against a positive control before recording its digest. Use the smallest
   passing fixture and record its result, whether a stub, a throwaway
   conforming build or a stub of a missing prerequisite. A red on the base
   does not show that a case can pass. If the operator accepts a bounded attempt
   before complete proof, record the exact coverage exception and remaining evidence
   gate. Preserve useful scratch results; never discard the only evidence or
   imply that a reference passed when it did not. Keep reference behaviour out
   of the dispatch baseline unless it is deliberately delivered as a separate
   implementation change.

   If the oracle is expensive to run, take the small iteration sample,
   the final matrix by runtime and seat, and the changes that invalidate
   a result from the card. Run targeted cases from the sample while editing.
   Reuse a result only for the same seat and revision if nothing has
   invalidated it. Reuse never removes a frozen gate or replaces fresh
   independent verification of the final candidate.

   For a case that sends a signal or depends on the order of concurrent work,
   use two conforming stand-ins that do the work in different orders and
   prove ten passing runs on each. The fixture writes its witness before
   sending the signal. If the cold read adds or changes such a case, repeat
   the ten runs on each stand-in.

   The existing operator-authorised coverage exception applies to the twenty
   runs and the other coverage rules in steps 4, 6 and 7 and the cold read.

   Before freezing a case that loops through many settled page loads or
   otherwise takes a long time, time a green-path run against a passing
   build or a stub, or require an explicit timeout sized to the loop.
   A red-only run can exit before exercising the green path's duration.

   Where [Regression rehearsal](../autometta-card-review/SKILL.md#regression-rehearsal)
   applies, a stand-in that passes only this card's test is not enough.
   Run the existing tests against the stand-in as well.

7. **Digest and record.** `scripts/check-contract-test-gate.sh print
   <<test-file>>` prints the digest. The card's Contract test section
   carries `Test file`, `Assertions digest` and an `Oracle proof` line:
   which assertion fails today and why. Fill in `## Checks` with the literal
   commands and their expected base outcomes. Commit the test and card together.

   Leave `Oracle proof`, baseline counts, `Cold read` and preparation lines
   marked `pending`. Fill in each entry only once its evidence exists.

   Lint's `neighbour-checks` note names the six tests most carried by the
   last five cards that landed on each file this card changes; `git log`
   finds the same cards by hand. Rehearse those tests once before queueing.
   Add one of their Checks to this card only where it guards something this
   change could break. A `small` card gets no note.

   If the card changes how a command is called, include every smoke that
   stubs that command in its Checks.

   Omit any smoke found by these two searches from Checks only after it has
   run in the regression rehearsal, or under an authorised coverage exception.
   Record the reason on the card in either case.

8. **Lint and queue.** `scripts/card-lint.sh --strict <<card>>` must exit 0;
   it checks that the block names this card, carries no NONE marker and
   matches the recorded digest. Run `autometta card-test REPO CARD` on the
   committed base and review its receipt. Obtain one independent cross-family
   cold read by default, respecting any authorised pairing exception recorded
   on the card. On an ordinary card, the cold read is optional under
   [Preparation by card tier](../autometta-card-review/SKILL.md#preparation-by-card-tier).
   The receipt is advisory when the card is queued.

An oracle or harness defect found while freezing or re-freezing (a gate that
misreads the test, a fixture the seat cannot reach) is recorded with
`autometta-learning-log`, whether or not the recovery policy let you repair it.

For a setting declared tunable after landing, follow “Tuning after landing” in
`docs/dispatch-contract.md`. Exercise the agreed run value explicitly, check
the production range, and retain the behavioural assertions across later tuning.

## Browser cases

- For a test that intercepts a route, call
  `page.unrouteAll({ behavior: 'ignoreErrors' })` before the case ends, because
  a late prefetch can reach a closed page.
- Register listeners and response waits before the navigation, reload or
  click that triggers the event. A listener registered afterwards can miss
  hydration.
- Playwright's `goto` to the current URL with only a fragment change does not
  load a new document. Navigate through `about:blank` or call `page.reload()`,
  and check that every load of a multi-load case started afresh.
- New UI can capture a first-match selector such as `querySelector`. Grep
  the frozen specs for these selectors on every class the card reuses and
  pin the new element's document order on the card.
- Playwright CSS locators cross open shadow roots. Read the count after the
  component mounts and use `:visible` when a hidden duplicate is intended.
- Computed style does not prove rendered output, since WebKit can report a
  CSS filter on an SVG element without drawing it. Judge colour and
  visibility from screenshot pixels in WebKit as well as Chromium, counting
  only lit, coloured pixels. To isolate an element, hide its siblings one
  by one and keep its ancestors.
- For clipped or cropped imagery, including fallback images, automate a
  screenshot probe of edge pixels at several angles in both engines. Compare
  the pixels with a known-good renderer in each engine and include a control
  whose unsupported crop fails the probe.
- To check that a card leaves a picture unchanged, compare it with the picture
  from the base build served in the same run. If a hash literal is unavoidable,
  say on the card that a later approved picture change supersedes it.
- For a card that changes rendered output, freeze at least one case on a first
  visit with no saved settings.
- If a card changes the opening state or a preset, list the frozen picture
  contracts that seed other values and rerun them.
- When the card requires steady layout, sample the main figure's document
  position across every changing state at each tested width.
- For responsive hydration, compare horizontal position and width before and
  after hydration at each breakpoint and its neighbouring widths, with and
  without a space-taking scrollbar. Remove Chromium's default
  `--hide-scrollbars` argument and record `innerWidth` and `clientWidth` in
  each engine for both conditions.
- Before requiring trace capture from specs with custom browser contexts or
  fixtures, rehearse them in trace mode on the runtime the seat uses. Open the
  trace artefact and record the working runtime version on the card. If
  command-line tracing fails while assertions pass, check that a library
  context trace captures the same actions.
- Round the value passed to `fill()` on a range input to the input's step.
  Playwright refuses a value the browser would change.
- Start the keyboard case from its own fresh starting point before any
  trial click, because a click moves the sequential focus position. Use real
  Tab and Enter presses and add controls that reject skipped and invisible
  focus.
- Run a no-JavaScript pointer case in a fresh page with fixed banners still
  present. Scroll the target to a reachable position and fail if it cannot
  be clicked. Never force the click or hide the banner.
- Before freezing an exact hash of a GPU-rendered frame, read it over at
  least ten cold loads with other GPU work running. If any load misses,
  freeze a pass on any of three loads or a tolerance. Record the loads read.

## Timed cases

- Judge speed as a ratio to the base build timed in the same run. The base
  run serves only as the performance baseline, and the permitted ratio is
  a literal on the card, never derived from the run. An absolute wall-clock
  literal holds only on the host state where it was measured, so when one
  is unavoidable, measure it at seat priority (`taskpolicy -c utility` for
  a utility-priority seat).
- A fixed wait before reading changing state is a timing literal too, so
  wait for the state itself.
- When a passing reference exists, run the whole browser contract on it
  once at seat priority before freezing.
- Before every timed suite, including the first, the seat that will run it
  starts nothing for five minutes and then takes the GPU reading below, as
  the wait alone cannot establish that the host is idle. Do not leave a
  timed case until the end of a long GPU suite.
- The independent verifier's run decides a timed criterion. The worker
  records its readings as evidence. Never require both seats to pass it.
- Before each timed suite, record `uptime`, then run
  `ioreg -r -c AGXDeviceUserClient -d 1` (Apple silicon) twice, ten seconds
  apart. Subtract each process's earlier `accumulatedGPUTime` (in nanoseconds)
  from its later reading. The host is idle when no process except the window
  server gained one second or more. Name any process that did, including a
  local training run, and ask for it to be paused or record the reading as
  taken on a busy host. See [the shared-host lesson](../../docs/lessons.md#shared-host-gpu-contention).
- The seat that runs the timed suite takes the reading itself. A Codex
  workspace-write seat can run `uptime` and `ioreg` but cannot run `ps`.
  Assign a check needing the process table to a host seat, the orchestrator
  or a Claude verifier.

## Reference builds

- Keep a worktree read-only while it is served for literals. Run mutation
  and bite checks in a scratch copy.
- Before drafting, compare every counter the test pins with the base at
  every tier it covers. Explain each counter that moves. An unexplained
  move is a defect.
- Get one cross-family read of a non-trivial reference diff before freezing.
  Measure whether each finding is reachable in the shipped configurations,
  fix those that are and record the rest on the card as accepted limits with
  their measured incidence. Scope any second read to the named fixes.
- Agreement with a reference alone cannot establish correctness. Check a
  region measure against the underlying maths and match a solution against
  an independently continued one, since any exact solution can be on the
  wrong branch.

## When a verifier disputes the test

Identify the approved observable behaviour and the assertion that measures it.
On the preserved candidate show the old assertion rejecting a valid case,
then show the corrected test accepting that case and rejecting a deliberately
invalid one. Save commands, outputs, candidate revision, both tests and both
digests. Run the existing regression checks affected by the change. For a
numeric bound reproduce the reference at the production interface precision,
seeds and units. For a fixture validate it against the production schema
before exercising the assertion. An implementation-specific expectation needs
a requirement that calls for that implementation.

After amending an oracle or its fixture, run the literal command declared
on the card and exercise the post-dispatch assertions with the production
parser used by the harness. When the declared check has a timeout, cover
both termination outcomes: the check finishes in time and the check is
cut off.

An orchestrator may re-freeze a demonstrated test defect within the agreed
criteria. A new tolerance, narrower coverage, changed reference behaviour or
a decision between two plausible meanings goes to the operator. If the card
also has implementation defects, account for each before independent acceptance.

## Superseding frozen assertions

- For a batch that re-freezes earlier contracts, write a moved-case map
  before dispatching the oracle authors. For each case, name the test it is
  removed from and the test where it is re-frozen. Give the map to both the
  amending and receiving authors.
- The orchestrator decides which assertions are superseded before queueing
  the new card. A worker never edits its own card's frozen block. The worker
  may edit an earlier card's frozen block only under an amendment the new card
  names, identifying the earlier card, its test and the old digest, with every
  assertion that moves listed with its old and new expectation and no others
  permitted to move. The new card freezes an `owners` case that checks the new
  digest, and the verifier compares the diff with the amendment's list.
- Quote the operator's written words naming the new behaviour on the new
  card. Those words constitute approval and cover only the assertions that
  the new behaviour contradicts.
- Superseding is an authorised change of requirements. Loosening, narrowing
  or dropping an assertion because a candidate fails it, without those
  words, would weaken a historical frozen test and remains forbidden.
- Grep every frozen test for the old literals. For the cold reader, list each
  assertion in each affected block as `moves` or `carried forward`, with
  its old and new expectation.
- Search the tests and cards for the old digest too. Another card's test can
  pin it. Amend that test by name on the new card and repeat the search for
  its own old digest.
- Change only the assertions that move in the earlier test. Record the date,
  reason, new card and old and new digests in an amendment on the earlier card.
- If the orchestrator amends the test before queueing, the amended test stays
  red until the new card lands. Declare it as a red
  Check on that card and do not include it as a green Check on any other card.

## Done when

- Every criterion and constraint maps to a frozen assertion or an explicitly
  authorised supplemental evidence gate with a seat and command.
- The test fails on the base at a named assertion for the card's reason.
- Every frozen case has passed once against a positive control, or an
  authorised coverage exception names the cases that have not.
- Each real-script fixture case has a recorded reachability witness.
- Test, digest and Oracle proof are on the card, in one commit with the
  test.
- Scratch work is clearly labelled and separated from the dispatch baseline;
  preserve evidence before any cleanup.
