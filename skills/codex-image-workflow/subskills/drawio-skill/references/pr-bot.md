# PR Diagram Bot — reviewing `.drawio` changes as pictures

Goal: in CI, for every `.drawio` file a pull request touches, render the base
version, the head version, and a colour-coded diff, then post them as a
sticky PR comment (and the job summary) so reviewers see pictures instead of
raw XML diffs.

Read this when you're setting up (or troubleshooting) automated PR diagram
review for a repo.

## Pieces

- `scripts/prdiff.py` — the script. `changed_drawios()` finds what changed
  (`git diff --name-status`); for each file it exports base/head PNGs via the
  draw.io CLI and, for modified files, chains `drawiodiff.py` ->
  `autolayout.py` -> CLI export into a third diff PNG; `render_markdown()`
  turns all of that into one Markdown report.
- This package includes the local scripts, not a ready-to-enable CI action,
  workflow example, or runner guide. A local report does not upload images or
  post a comment.

## CI adoption boundary

If asked to add CI, use the target repository's existing approved CI tooling.
Confirm the runner dependencies, data visibility, event scope, and any write
permission separately. Do not enable a workflow or post a PR comment as part
of a local preview.

## Running it locally

```
python3 skills/drawio-skill/scripts/prdiff.py --base origin/main --head HEAD \
  --out-dir drawio-pr -o drawio-pr/report.md
```

`--base`/`--head` are any git refs or SHAs (`--head` defaults to `HEAD`);
`--repo` points at a different working tree (default: current directory).
Open `drawio-pr/report.md` to preview exactly what the PR comment will say.
