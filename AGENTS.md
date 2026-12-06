# Agent instructions

Read `CLAUDE.md` first: it holds the engineering, safety and clean-room rules every agent must follow.

## Git workflow

- Make changes on a new branch and open a pull request against the default branch (`main`).
- Never push or force-push directly to the default branch.
- Keep each PR small and focused on one change, with a title and description that say what changed and why.
- Merge your own PR once it is verified: checks pass and a review ran. An unattended background agent leaves its PR open for review instead. Ai may still push small fixes directly.
