# Chyren iOS branch protection

Current observation (2026-12-13): GitHub reports the PR branch safa/blk3131-avatar-first-ios as unprotected. This is a recommendation; no branch rule has been changed by this commit.

Protect main with a ruleset:

- Require a pull request before merging and at least one independent approval. The author cannot approve their own PR; Muse or another reviewer supplies the independent review.
- Require the branch to be up to date before merge.
- Require these checks from the latest commit:
  - Portable core tests
  - iOS simulator build
  - iOS UI + mock-gateway integration tests
  - Secret scanning (Gitleaks)
  - Dependency review
  - Inspect and stage Stitch design source
- Require conversation resolution and dismiss stale approvals when new commits are pushed.
- Block force pushes and branch deletion on main. Keep administrators subject to rules where practical.
- Do not permit direct pushes to main. Keep TestFlight separate from merge CI and manual-only.
- Require no open high-severity dependency finding or exposed credential finding before merge.

The dependency-review job is pull-request only and is skipped on branch pushes. Verify the exact status-check names after the first green Round 6 pull-request run. Do not require the pull-request-only check on push events.
