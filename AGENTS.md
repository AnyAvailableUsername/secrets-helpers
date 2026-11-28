# Agent notes

- Windows PowerShell secrets helper for age. `Install-SecretsHelpers.ps1` copies scripts to `%LOCALAPPDATA%\secrets-helpers` and adds a `secrets` function to `$PROFILE.CurrentUserAllHosts`; do not run it, `secrets init`, `secrets encrypt`, or `secrets decrypt` against real data as smoke tests. See `README.md`.
- Commands resolve the nearest Git root from the current directory (`.git` directory or file) and error if none. `secrets init|encrypt|decrypt` dispatch to `Init-Confidant.ps1`, `Encrypt-Secrets.ps1`, and `Decrypt-Secrets.ps1`; direct scripts accept `-RepoRoot`.
- One private identity per user at `%APPDATA%\age\keys\identity.txt`; `secrets init` creates it if absent and appends its public key to the repository's `.confidants` when not already listed. Never put private keys in the repo or `.confidants`.
- Mapping inserts/removes `.encrypted` immediately after `.secret`: `table.secret.xlsx` <-> `table.secret.encrypted.xlsx`; extensionless and multi-extension names are supported.
- Discovery uses `rg --files --hidden --no-ignore`, includes hidden and git-ignored files, excludes `.git`, and skips files that already have `.encrypted` immediately after `.secret`.
- Encrypt and decrypt use temp output then replace. `decrypt` overwrites local `.secret` files; encrypt local edits first. Requires `age`, `age-keygen`, and `rg` on `PATH`.
- No test, lint, or CI configuration is present; keep changes narrow and keep test data outside the repo.
