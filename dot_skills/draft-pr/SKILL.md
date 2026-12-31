---
name: draft-pr
description: >
  Draft a pull request title and body for the current Git branch into local
  Markdown files under .git/draft-pr/. Use for "draft-pr", "draft-pr against
  BRANCH", "draft a PR", or "write the PR title and body". Can rename an
  unclear local branch. Never pushes, commits, or opens the PR.
---

# Draft PR

Draft the PR title and body for the current branch against one base branch.
Save the title and body as two files in the Git directory. The user reviews, pushes, and opens the PR later.

## Rules

- Change Git state only with `git branch -m` in Step 4.
  Leave the push, commit, stash, rebase, merge, and PR creation to the user.
- Describe the complete change `<base_ref>...HEAD`. One commit is only part of the change.
- Report only checks that the commits, the diff, or this session show. Write `Not run.` when no evidence exists.
- Keep the draft under the Git directory. The work tree stays unchanged.

## Workflow

Resolve base → check status → draft text → name branch → write file → report.

### 1. Resolve the base branch

**Step:** Take the base from the request, such as `main` in `draft-pr against main`.
Without a base in the request, use `git symbolic-ref --short refs/remotes/origin/HEAD` and remove the `origin/` prefix.
When the remote `origin` exists, run `git fetch origin <base>`. If the fetch fails, use local refs and record the failure.
Use `origin/<base>` as `<base_ref>` when it exists. Otherwise use the local `<base>`.
Tell the user the base in one line: `Base: <base_ref> at <short_sha>`.

**Checkpoint: `base`** — Base name, `<base_ref>`, commit, source (request or default), and fetch result.

**Gate:** `git rev-parse --verify '<base_ref>^{commit}'` succeeds: **CONTINUE Step 2**.
No base in the request and no `origin/HEAD`: **STOP** and ask for the base.
The named base does not exist: **STOP** and list close matches from `git branch -a`.

### 2. Check the branch status

**Step:** Run these checks:

1. `git status --porcelain` prints nothing. Staged, unstaged, and untracked changes all fail this check.
2. `git branch --show-current` prints a name, and the name differs from the base name.
3. `git rev-list --count <base_ref>..HEAD` is 1 or more.
4. `git merge-tree --write-tree --name-only <base_ref> HEAD` exits 0. Exit 1 lists the conflicting paths after the tree ID.
   This command needs Git 2.38 or later.
   On an older Git, skip the check and record it as not run.

Record the behind count from `git rev-list --count HEAD..<base_ref>`.

**Checkpoint: `status`** — Result of each check, ahead and behind counts, and any conflicting paths.

**Gate:** All checks pass: **CONTINUE Step 3**.
Changes in the work tree: **STOP**, list the paths, and ask the user to commit or stash them.
Detached HEAD or HEAD on the base: **STOP** and ask the user to create a feature branch.
No commits ahead: **STOP**. There is no change to describe.
Merge conflicts: **STOP**, list the conflicting paths, and ask the user to rebase or merge.

### 3. Draft the title and body

**Step:** Read `git log --reverse --format='%h %s%n%b' <base_ref>..HEAD`, `git diff --stat <base_ref>...HEAD`, and the diff hunks that the summary needs.

Write the title with the subject-line rules of `caveman-commit`.
Pick the one type that covers the main change. Apply the title conventions in `git log`.

Write the body with `write-docs`. The body is a reference page for the reviewer:

```markdown
## Summary

<The reason for the change and its effect, in 1 to 3 sentences.>

## Changes

- <One bullet for each logical change, with real paths and symbols.>

## Validation

- <Command and result, or `Not run.`>

## Notes

<Breaking changes, migration steps, risks, follow-ups, and issue references such as `Closes #42`.>
```

Remove `## Notes` when it has no content.
If `caveman-commit` or `write-docs` is unavailable, apply the format above, and tell the user which skill was missing.

**Checkpoint: `draft`** — The title has 72 characters or fewer.
Each changed file in `git diff --stat` belongs to a bullet in `## Changes`.
Each validation line has evidence.

**Gate:** Checkpoint passes: **CONTINUE Step 4**. A file has no bullet, or a claim has no evidence: **RETURN Step 3**.

### 4. Name the branch

**Step:** Compare the current branch name with the change.
A clear name states the change type and the main subject, such as `fix/video2av1-review`.
A name fails when it is generic, such as `wip`, `dev`, `test`, or `patch-1`, or when it names different work.

For a name that fails, make a new name that follows the branch convention in `git branch -a`.
Without a convention, use `<type>/<scope>-<summary>` in kebab case, with the title type and 40 characters or fewer.
Before you rename, confirm both conditions:

- `git check-ref-format --branch <new_name>` succeeds.
- `git show-ref --verify --quiet refs/heads/<new_name>` fails, so no branch has that name.

When `git rev-parse --abbrev-ref '@{upstream}'` succeeds, ask the user before you rename.
The remote branch and any open PR keep the old name.
Then run `git branch -m <new_name>`.

**Checkpoint: `branch`** — The old name, the new name or the reason to keep the name, and the upstream state.

**Gate:** Name is clear, or `git branch --show-current` prints the new name: **CONTINUE Step 5**.
Name exists or fails the format check: **RETURN Step 4** with another name.
Upstream exists: **STOP** and ask. If the user declines, keep the name and **CONTINUE Step 5**.

### 5. Write the draft files

**Step:** Get the directory with `git rev-parse --path-format=absolute --git-path draft-pr`. This path is also correct in a linked worktree.
Create the directory. Set `<name>` to the branch name, with each `/` replaced by `-`, such as `fix-video2av1-review`.
Write two files:

- `<name>.title.md` holds only the title on one line, without a `#` prefix.
- `<name>.body.md` holds the body from Step 3.

If either file exists, first move it to `<name>.title.prev.md` or `<name>.body.prev.md`. The old file can contain edits by the user.

**Checkpoint: `draft_files`** — Both files exist, and `git status --porcelain` still prints nothing.

**Gate:** Checkpoint passes: **CONTINUE Step 6**. The write fails: **STOP** with the error.

### 6. Report the draft

**Step:** Print these items in chat:

1. The absolute paths of the title file and the body file.
2. The base ref and commit, the ahead and behind counts, and any fetch failure or skipped check.
3. The branch name, as `<old_name> → <new_name>` after a rename.
4. The title, and the full body in a `markdown` fence of four backticks, so fences in the body stay intact.
5. These commands for later use, with real values. Do not run them:

```bash
git push -u origin <branch>
gh pr create --base <base> --head <branch> \
  --title "$(cat <title_path>)" \
  --body-file <body_path>
```

**Checkpoint: `report`** — The chat shows both paths, the base, the branch, the title, and the complete body.

**Gate:** Report complete: **COMPLETE**.
