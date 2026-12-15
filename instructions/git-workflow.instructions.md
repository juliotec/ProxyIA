---
applyTo: "**"
description: "Git workflow: branches, updating from Longshot, fix check, nightlies (copilot-instructions.md sections 4, 5, 5b, 6, 10)"
---

# Git workflow (branches, updating, fix check, nightlies)
## 4. Branches
- longshot-main = official code, the base for everything. github main (nightlies) is never rewritten: merges only.
- All fork feature/change branches (any branch outside `main`, `longshot-main`, `play`, and `myfork/github-releases`): one change per branch, from the latest github/longshot-main (if the target code was already removed/rewritten on origin/main, discard the finding as obsolete in UPSTREAM.md, Log, with no branch); one topic per branch and PR (no refactor inside a fix, two fixes = two branches); no marker comments naming where a change came from in Longshot code.
- A branch needing another's code is stacked on it (based on that branch), noted in UPSTREAM.md, State; its PR waits until the parent merges. Rebase with `git rebase --onto <new parent> <old parent> <branch>`.
- Every fork branch is pushed to github by name; a rebased branch with --force-with-lease (never plain --force), always with `-c credential.helper=`, the token header, `GCM_INTERACTIVE=never` and `GIT_TERMINAL_PROMPT=0` (copilot-instructions.md, section 3). Tu fork en magicbean is only updated from this PC (forge.py, which force-pushes PR heads there).
- play = local-only throwaway integration branch: longshot-main + every finished fork branch merged except those on hold and the branches stacked on them (PR-GUIDE.md, On hold) and those in progress (ONLY a branch the user explicitly says is not finished and marks `in progress` in UPSTREAM.md, State; a finished branch whose PR is open in WIP awaiting the user's in-game nightly test is NOT in progress and MUST be merged into `play` and the nightly right away so the user can test it via the launcher); their tests run there; rebuilt from scratch on each update; never pushed.
- myfork/github-releases = fork-main (our release key) + GitHub workflows + play merged; pushed as github main without force. It carries every branch except those in progress (never merged until finished) and those on hold (removed by a commit bringing their files back to play's content, since github main is never rewritten); a PR never does.
- Launcher exception: no play; its myfork/github-releases is rebased onto github/launcher-main and pushed with --force-with-lease.
## 5. Updating from Longshot (when the user asks, before every PR the user asks for, and when a published PR is not mergeable)
- PR body, checklist and pr ready: C:\Julio\Agente\PR-GUIDE.md (this file covers only branches, rebase, fix check and nightlies).
A rebase always covers ALL branches, never partial, even when preparing a PR. In order, without asking:
UPSTREAM.md (State) holds the pre-rebase photo until step 10 updates it: after a context pruning, never use UPSTREAM.md to question or repeat steps already marked [x] in progreso.md.
1. Check Longshot main against github/longshot-main; update it if it lags (section 3); fetch github; show the new longshot-main commits (or that it has not moved).
2. Fix check (section 6) on every fork branch; note the ones Longshot already has: dropped from here on, their github branches deleted at step 8.
3. Rebase every branch onto longshot-main, including branches still on an older base when main has not moved; stacked branches with --onto their rebased parent.
4. Rebuild `play` from scratch inside its worktree (`C:\Julio\Agente\Temp\wt-play`, creating it if missing; never `git checkout play` in `C:\Julio\Agente\Longshot`): merge every branch except those on hold, the branches stacked on them and those in progress (section 4; still rebased, Fix-checked and pushed by name). Where two branches touch the same code, keep both sides. A test that breaks only because it matches another branch's text is fixed on its own branch (it must still fail on main and pass on the branch), then play is rebuilt.
5. Run every branch's related tests on play (section 7).
6. Merge play into myfork/github-releases; resolve conflict files as UPSTREAM.md, Conflict files says (scripts/release.py: keep both, then run tests/test_release.py); any conflict file not listed there is always resolved taking play's version (git checkout --theirs <file>), since myfork/github-releases carries no game or renderer code of its own outside play. Longshot's release system lives in MagicBeanDev/Tooling and MagicBeanAdmin/Release, so our scripts/release.py and .github/workflows/{release,build-linux,build-windows}.yml stay fork-only; port builder/CI step changes from origin/main (e.g. scripts/ci_shaders.sh) into build-linux.yml and build-windows.yml when the builder requires them, and do not copy .forgejo workflows.
7. List in the reply what will be pushed and which dropped branches will be deleted on github.
8. Push the rebased branches by name with --force-with-lease, then myfork/github-releases to github main without force; delete the dropped branches on github.
9. Check once that the nightly run exists (section 10).
10. Record it in UPSTREAM.md: State (new hashes), Fix check, Log.
11. Progress: after the push and the nightly check, report to the user what was done (branches rebased, tests, what was pushed, the nightly run id), then ask when to check the nightly result (it takes 30+ minutes; never wait for it).
- The launcher: first check LongshotLauncher main against github/launcher-main and update it if it lags, the same way (C:\Julio\Agente\LongshotLauncher, origin/main to refs/heads/launcher-main of juliotec/LL-Upstream); then rebase its myfork/github-releases onto github/launcher-main (conflict files in UPSTREAM.md), no local dotnet build (its Release run on GitHub Actions compiles it; a failure there is fixed and pushed again), push with --force-with-lease.
## 5b. Adding a new or changed branch to the nightly (Longshot has not moved)
1. Check Longshot main against github/longshot-main; update it if it lags (section 3); fetch github; if longshot-main moved, do section 5 instead.
2. Fix check (section 6) on the branch; it must be based on the current longshot-main (or its parent, if stacked). A changed branch is one already in play that got new commits or was amended (e.g. after a review).
3. Work on `play` via its worktree (`C:\Julio\Agente\Temp\wt-play`, creating it if missing; never `git checkout play` in `C:\Julio\Agente\Longshot`). New branch: merge it into play (no rebuild needed). Changed branch: rebuild play from scratch (section 5, step 4), since play holds its old version; a branch coming back from hold counts as new, and its removal commit on myfork/github-releases is reverted before the merge (step 5) so its content returns; a branch stacked on it is rebased with --onto first.
4. Run its related tests and those of the branches it overlaps on play (section 7).
5. Merge play into myfork/github-releases (conflict files as in section 5, step 6).
6. List in the reply what will be pushed.
7. Push the branch by name (a changed one, and any branch rebased onto it, with --force-with-lease), then myfork/github-releases to github main without force.
8. Check once that the nightly run exists (section 10).
9. Record it in UPSTREAM.md: State (new row or new hash), Log.
## 6. Fix check
On every rebase and before every PR, for every fork branch:
1. git cherry github/longshot-main <branch> (a "-" means the same patch is already there).
2. Run the branch's own test on github/longshot-main and read the branch's changed code alongside the corresponding function/block on github/longshot-main: if the test passes there, or Longshot already implements the same fix or behavior with different names/structure, Longshot already has it (maybe by another PR, with a different patch).
- In the fix check, always clean the temporary worktree with git reset --hard && git clean -fd between branch and branch, and delete the worktree as soon as the fix check is over.
- Either way the branch is dropped: not rebased, not merged into play, no PR; delete its github and local branches immediately, and record it with a YYYY-MM-DD date only in that day's entry of the latest Fix check and in the Log of that session - never keep permanent lists of deleted branches in UPSTREAM.md. Record every check there too (dated YYYY-MM-DD), even when nothing is dropped. A branch stacked on a dropped one is rebased with --onto github/longshot-main and noted in UPSTREAM.md, State.
## 10. Nightlies
- Built only by GitHub Actions on juliotec/L-Upstream; never built or packaged locally. Only a push to github main (or a v* tag) starts one; a commit whose message has [skip ci] does not.
- Launcher nightly (`juliotec/LL-Upstream`, `C:\Julio\Agente\LL-Upstream`): update `launcher-main` from `LongshotLauncher` `origin/main` if it lags, rebase `myfork/github-releases` onto `launcher-main` (keeping `src/update/releases.rs`, both `release_keys.json`, `scripts/release.py` and `.github/workflows/release.yml` per UPSTREAM.md, Conflict files), push `myfork/github-releases` to `origin` `main` (and `myfork/github-releases` with `--force-with-lease`), or dispatch `release.yml --repo juliotec/LL-Upstream` via `Tools\scripts\gh_dispatch.py` if `main` already matches the target head.
- Push one commit, check once that its run exists, and do not push again while it runs (a newer push makes the running nightly skip); ask the user when to check it again.
- A failed nightly publishes nothing: read its failing step's log (or if the run has 0 jobs / empty log, read the commit's check-run annotations via `/commits/<sha>/check-runs` -> `/check-runs/<id>/annotations` for the exact YAML/workflow error), fix it (on the branch, or in .github/workflows when the workflow is the cause) and push again. The release is made by the job's own GITHUB_TOKEN (contents: write), not the classic push token, so a missing or failed release is a workflow or secret problem (a stale release.yml calling a script Longshot removed, or RELEASE_SIGNING_KEY unset), never the push token. If a published nightly breaks the game, the user reinstalls the previous one from the launcher (the last 5 stay) or main is reverted.
