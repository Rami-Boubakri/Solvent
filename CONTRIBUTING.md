# Contributing

## Workflow
1. Open or pick an issue (one issue per finding).
2. Sync: `git checkout main && git pull`
3. Branch from main using the naming below.
4. Commit with Conventional Commits.
5. Open a pull request using the template. The other owner must approve.
6. Squash and merge only. The head branch is deleted after merge.

## Branch names
| Type | Example |
|------|---------|
| Finding write-up + PoC | `audit/F-04-unit-mismatch` |
| Fix | `fix/F-02-oracle` |
| Tests | `test/invariant-solvency` |
| CI / tooling | `ci/slither-aderyn` |
| Docs | `docs/readme` |
| Maintenance | `chore/github-templates` |

## Commit messages
Follow [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `test:`, `docs:`, `ci:`, `chore:`, `refactor:`.

## Rules
- One finding per pull request.
- Shared contracts: each owner edits only his own functions.
- Run `forge fmt`, `forge build` and `forge test` before pushing.
