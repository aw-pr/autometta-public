# Stage card 384: A cold read works on a pinned copy of the commit

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/384-cold-read-pinned-snapshot
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261219-e3f6
- **Also closes:** P-20261222-5153
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** scripts/card-cold-read.sh, scripts/card-cold-read-pinned-contract-smoke.sh, scripts/card-cold-read-contract-smoke.sh, stage-cards/315-card-cold-read.md
- **Pairing rationale:** Sol 6.2 makes a narrow change to one Python-in-bash script and applies a given patch. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

`scripts/card-cold-read.sh` starts the reader in the author's live worktree. Twice in December that worktree moved under it: a review of batch 327 to 340 spanned two revisions, and the reader of card 354 saw HEAD change and the frozen test vanish before it could check the digest. The receipt does not say which commit was read. Replies also link files by absolute path, so a reply cannot be committed as written.

## Objective

The reader works in a temporary copy of the commit at REPO's HEAD, whatever happens to REPO meanwhile. The receipt names that commit, and the prompt asks for links relative to the repository root.

## Inputs (read these in your own context)

- `scripts/card-cold-read.sh`
- `scripts/card-cold-read-pinned-contract-smoke.sh` (frozen)
- `scripts/card-cold-read-contract-smoke.sh` and `stage-cards/315-card-cold-read.md`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-cold-read.sh`: the pinned copy, by the table below, and usage text that says the read is of the commit at HEAD.
2. `scripts/card-cold-read-contract-smoke.sh`: this card authorises one amendment to card 315's frozen block, the patch under "Amendment to card 315", and nothing else in it. Apply it exactly as printed with `git apply`.
3. `stage-cards/315-card-cold-read.md`: put the new digest on the `Assertions digest` line. Append a section headed `## Amendment for card 384, <day> <month> <year>` that names P-20261219-e3f6 and P-20261222-5153, quotes the operator's words given below, says in one or two sentences what changed and why, and gives both digests in full. Leave the rest of the card as it is.

`scripts/card-cold-read-pinned-contract-smoke.sh` is the frozen contract test. It is in Path claims only so that it lands with the card. Do not edit it.

## Constraints

| Element | Rule |
|---|---|
| Commit | Resolve REPO's HEAD once, to its full id, before reading any card. Everything the reader gets comes from that commit. Refuse a REPO with no commit |
| Copy | A Git checkout of that commit with its history, in a new temporary directory outside REPO. Make it with `git clone --shared`, not `git worktree`: a registered worktree changes the author's repository and outlives a killed read |
| REPO | Not written to. During and after the read its refs, HEAD, index, worktree list, local config, status and the files under its Git directory are as before |
| Reader | Starts in the copy, and the Codex `-C` argument is the same path |
| Cards | Each named card in REPO must equal the one in the commit. Refuse one that is edited, staged, untracked or deleted, before any reader starts, and tell the author to commit it. Card 315's existing refusals stay |
| Other uncommitted work | Neither shown to the reader nor a reason to refuse |
| Route | `.autometta.local.yaml` is still read from REPO. It is not in the commit |
| Prompt | Add a request to write file links `relative to the repository root` and never as absolute paths |
| Receipt | Add one key, `commit`, with the full id. `repo` still names REPO. The saved reply is still the reader's exact bytes |
| Clean-up | The copy is gone after a success, a transport error, an empty reply and a refusal |

A read killed by a signal may leave its temporary copy, as it may leave its temporary reply today. Reader commands, models, permissions, subscription checks and publication stay as they are. Standard library Python and Git only.

Never start a real reader or `op-fetch` for this card. Every test uses the fakes in the two smokes.

### Amendment to card 315

The operator approved P-20261219-e3f6 on 22 December 2026 with "Approve non-policy, report after". It asks for a read from a throwaway worktree at a commit recorded in `REPLY.json`, which card 315's block forbids. The assertions that move are in the cases `claude` and `codex`.

| | |
|---|---|
| Old expectation | The reader runs in REPO, on cards that were never committed, and the receipt has no `commit` |
| New expectation | The fixture commits its cards, the reader runs in a directory outside REPO that is gone afterwards, and the receipt has `commit` |
| Carried forward | Every other assertion, in `claude`, `codex`, `refuse`, `routes`, `error`, `empty` and `control`. `refuse` commits its empty card and its escaping link, so each is still refused for its own fault. `routes` commits the cards for the same reason, and its manifest stays untracked |
| Old digest | `sha256:95cf8ac394c3fad91983abb248d03f138d77e5d44871f8c65717915c1e521ec0` |
| New digest | `sha256:00a0359094aa3fded50337aa6470645801e17b8806117f8c765c4c4254d773d1` |

```diff
--- a/scripts/card-cold-read-contract-smoke.sh
+++ b/scripts/card-cold-read-contract-smoke.sh
@@ -46,2 +46,8 @@
 (repo/"other").write_text("NOT_PROMPT_INPUT")
+def commit():
+    sp.run(["git", "-C", repo, "add", "-A"], check=True)
+    sp.run(["git", "-C", repo, "-c", "user.name=Fixture", "-c", "user.email=test@invalid",
+            "commit", "-qm", "cards"], check=True)
+    return sp.check_output(["git", "-C", repo, "rev-parse", "HEAD"], text=True).strip()
+pinned = commit()
 ref = "op://Fake Vault/fixture/credential"
@@ -146,4 +152,6 @@
     (repo/"blank").touch()
+    commit()
     refuse("empty card", inputs=["blank"])
     (repo/"external").symlink_to(refs)
+    commit()
     refuse("escaping link", inputs=["external"])
@@ -178,4 +186,5 @@
         return argv[argv.index(key)+1] if key in argv and argv.index(key)+1 < len(argv) else None
+    check(Path(cwd) != repo and repo not in Path(cwd).parents and not Path(cwd).exists(), "snapshot")
     if case == "claude":
-        check(cwd == str(repo) and "-p" in argv and option("--tools") == "Read,Glob,Grep"
+        check("-p" in argv and option("--tools") == "Read,Glob,Grep"
               and "--strict-mcp-config" in argv and "--dangerously-skip-permissions" not in argv, "Claude tools")
@@ -183,3 +192,3 @@
     else:
-        check(argv[0] == "exec" and option("-C") == str(repo) and option("--sandbox") == "read-only"
+        check(argv[0] == "exec" and option("-C") == cwd and option("--sandbox") == "read-only"
               and "--dangerously-bypass-approvals-and-sandbox" not in argv, "Codex sandbox")
@@ -199,3 +208,3 @@
         return hashlib.sha256(raw).hexdigest()
-    expected = dict(author=author, reviewer=case, model=model, route="subscription", repo=str(repo),
+    expected = dict(author=author, reviewer=case, model=model, route="subscription", repo=str(repo), commit=pinned,
                     reply=str(reply), sha256=digest(b"review findings\n"),
```

## Checks

- red: bash scripts/card-cold-read-pinned-contract-smoke.sh
- green: bash scripts/card-cold-read-contract-smoke.sh
- green: bash scripts/card-cold-read-contract-smoke.sh codex
- green: bash scripts/card-cold-read-contract-smoke.sh refuse
- green: bash scripts/card-cold-read-contract-smoke.sh routes
- green: bash scripts/card-cold-read-contract-smoke.sh error
- green: bash scripts/card-cold-read-contract-smoke.sh empty
- green: bash scripts/card-cold-read-contract-smoke.sh control

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage.

1. **The copy does not move (P-20261222-5153).** Both seats run Check 1 and observe exit 0 and `PASS: 384-cold-read-pinned-snapshot` on the candidate (red on the base). Its eight cases are the whole of criteria 1 to 4. For this one, `moving_codex` and `moving_claude` name the reader: a fake reader switches the live worktree, deletes the cards and only then reads. It still finds the pinned files, cards, HEAD and history, and the receipt names the pinned commit.
2. **Only committed work is read, and REPO is left alone (P-20261219-e3f6).** `uncommitted`: unrelated edits stay with the author and do not stop the read. `refuse`: a card edited, staged, untracked or deleted, and a REPO with no commit. `untouched`: REPO is the same during and after a success, a transport error and an empty reply, and nothing temporary is left.
3. **Links are asked for relative to the root (P-20261219-e3f6).** `links` for both readers, and `usage`.
4. **The amendment is recorded.** `owners` finds card 315's block at exactly the new digest, and the digest and dated note on its card.
5. **Card 315 still holds.** Both seats run Checks 2 to 8 on the candidate and observe exit 0 on each (all exit 0 on the base with the old block).
6. **Diff review.** The verifier reads `git diff <dispatch-base-sha> --` for the Path claims with the recorded SHA. It cites the lines that resolve HEAD once and check out that id rather than whatever HEAD the clone finds, the manifest read from REPO, and the removal of the copy on every normal return. It confirms that card 315's new section quotes the operator's words, that reader commands, models, permissions, subscription checks and publication are otherwise unchanged, and that only the Path claims changed. Anything else goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/card-cold-read-pinned-contract-smoke.sh`
- **Assertions digest:** `sha256:05b3b9ce28dbacec411fbaef1d8c27bfb6729511b4db83a1ea9a18ae73d3e91d`
- **Oracle proof:** At base `d640c2e4`, Check 1 exits 1. First failure, `moving_codex: claude author: the reader saw note.txt as 'moved under the reader\n'`, which is the reported fault. Every other case is red too: `moving_claude` for the same reason, `uncommitted` because the reader sees uncommitted work, `refuse` because an edited card is read, `untouched` because the reader starts in the live worktree, `links` and `usage` for missing text, and `owners` because card 315's block is not amended.
- **Residual risk:** The readers are fakes, so the tests show where a reader starts and what it is asked, not whether a real one obeys the request for relative links. A reply may still hold an absolute path. The receipt's `repo` and `reply` are absolute by card 315's design. The copy borrows REPO's objects, so pruning the pinned commit from REPO during a read would break it.
- **Preparation receipt:** Harness card. Seat check, claims closure (no other tracked script calls the helper), base red, negative-case cross-check, regression rehearsal, strict lint and card-test ran. A disposable stand-in with the patch applied passed Checks 1 to 8 on the host and under `codex sandbox -P :workspace` (codex-cli 0.179.0, macOS 27.4). Of 31 altered stand-ins, 30 turned their named case red in one of the two smokes (`mut384.log`, author scratch, not committed). The other drops one of two guards against a card that links outside the repository, and dropping both turns `refuse` red. Against the stand-in the unamended card 315 smoke fails `claude`, `codex`, `error` and `empty`, and passes `refuse` and `routes` only because its cards were never committed. No preparation usage meter ran.

## Out of scope

Rewriting a reply after the fact, a choice of commit other than HEAD, the manual cold-read commands in `skills/autometta-card-review/SKILL.md`, and changes to the reader models or routes.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root, one at a time, and record revision, command, exit and the last output line. The verifier checks both frozen digests and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, a frozen block altered beyond deliverable 2, or a change outside Path claims fails acceptance.

## Family-specific notes

The Checks need Bash, Git, jq, yq and Python 3, and neither network nor process table.
