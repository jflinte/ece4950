---
name: ticket-pr
description: Use when completed ticket work on a typed issue branch is ready to commit, verify, push, and open a pull request, or when cleaning up its branch after merge.
---

# Finish an ECE 4950 Ticket

Publish completed work for one issue in `jflinte/ece4950`. Run Git, verification, and GitHub CLI commands from the selected ece4950 repository root. Use `--repo jflinte/ece4950` for repository-scoped `gh` commands.

## 1. Resolve the ticket branch

Run:

```powershell
git branch --show-current
git status --short --branch
```

The branch must match:

```regex
^(feat|fix|test|chore)/issue-([0-9]+)-[a-z0-9-]+$
```

Capture group 2 as the issue number. If the checkout is not on a ticket branch, inspect `git worktree list` to locate an already-configured checkout for the requested issue. Continue only when exactly one match exists; otherwise stop and ask the user to select the intended checkout or run `ticket-get`.

## 2. Read the issue and local plan

Read `.tickets/issue-{number}.md` for the title, implementation plan, and test plan. If it is absent, retrieve read-only issue data with:

```powershell
gh issue view {number} --repo jflinte/ece4950 --json number,title,body,url
```

Do not create local ticket notes during PR completion. If no local test plan is available, derive a concise checklist from the actual verification commands.

## 3. Check the completed change set

Inspect both working-tree changes and commits relative to `origin/main`:

```powershell
git status --short
git log --oneline origin/main..HEAD
git diff --stat origin/main...HEAD
```

If there are no uncommitted changes and no commits ahead of `origin/main`, report that there is nothing to publish and stop. If only commits remain, do not create an empty commit.

## 4. Verify before publication

### Documentation & OKF Review
Before building or committing, review the complete change set for documentation impact. Read `docs/okf/index.md` and inspect whether architecture, computer vision algorithms, motor control, state machine workflows, hardware specs, or test procedures changed:
- Update affected OKF concepts in `docs/okf/`.
- Update indexes when concepts were added, moved, renamed, or removed.
- Add a dated entry to `docs/okf/log.md`.
- Validate the bundle:
  ```powershell
  uv run --no-project --python 3.12 scripts/okf_manager.py --validate
  ```
- Confirm README provides accurate instructions.

### GitNexus Graph Change Detection
Run graph change analysis to map git diffs to indexed symbols and affected execution flows:
```powershell
node .gitnexus/run.cjs detect-changes --scope all --repo .
```
Verify that unexpected execution paths or unhandled caller impacts were not introduced.

### MATLAB Verification
Verify all modified MATLAB code:
- Ensure modified `.m` files parse without syntax errors.
- Run project test scripts (e.g., `DegreeTest.m`, `Cameratest.m`, or automated unit tests) via MATLAB MCP or `matlab -batch`.
- If Simulink models were modified (`.slx`), verify model integrity.

Do not claim readiness if a required available check fails.

## 5. Review, stage, and commit

Review all changed and untracked paths before staging. **`.tickets/` is local working state and must remain uncommitted.**

Stage only the specific expected ticket paths:

```powershell
git add -- path/to/file1.m path/to/file2.m
git status --short
git diff --cached --stat
```

Stop before committing if the stage contains secrets, large generated artifacts, or unrelated changes. Commit with conventional style and an issue reference:

```powershell
git commit -m "feat: add washer detection algorithm (issue #{number})"
```

Choose the type and summary from the actual change.

## 6. Push the branch

Push the current branch. If it has no upstream, set one explicitly:

```powershell
git push --set-upstream origin {branch}
```

Otherwise run `git push`. Stop and report authentication or permission failures.

## 7. Create the pull request

Build a concise title from the issue and actual changes. Create a pull request targeting `main`:

```powershell
$body = @'
## Summary

Closes #{number}

## Changes

- {concise description of the completed changes}

## Test Plan

- [x] {actual verification command and result}
- [ ] {unavailable check and reason, if any}
'@

$body | gh pr create --repo jflinte/ece4950 --base main --head {branch} --title "{title}" --body-file -
```

Replace the brace fields with real values. Capture and report the pull-request URL.

## 8. Move the issue to in review

```powershell
gh label create "in review" --repo jflinte/ece4950 --color a371f7 --description "Has an open pull request under review"
gh issue edit {number} --repo jflinte/ece4950 --remove-label "in progress" --add-label "in review"
```

An already-existing label is not an error. If label or issue mutation fails, warn the user but do not invalidate an already-created pull request.

## 9. Report completion

Tell the user:
- Pull request created, with its URL
- Verification commands and results
- Issue #{number} moved to **in review**
- `Closes #{number}` will close the issue when the pull request merges

## 10. Clean up the branch after merge

Run this only after the pull request has merged:

```powershell
gh pr view {number} --repo jflinte/ece4950 --json state,baseRefName,headRefName,headRefOid
```

Require `state` = `MERGED`, `baseRefName` = `main`, and `headRefName` = the issue branch. Then:
1. Confirm working tree is clean (except `.tickets/`, which is preserved).
2. Switch to `main` and update: `git checkout main; git pull --ff-only origin main`.
3. Delete local issue branch: `git branch -d {branch}` (or `git branch -D {branch}` if squash-merged).
4. Delete remote branch if it still exists: `git push origin --delete {branch}`.
