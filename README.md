# Repository secrets with age

Keeps plaintext secrets local and commits only age ciphertext. Secret files contain
`.secret` or `.env` in their name; `.env` is an alias for `.secret`. Ciphertext inserts
`.encrypted` immediately after the marker, preserving the original name. Both files stay
on disk; nothing is deleted. Every command works on the nearest Git repository root, found
by walking upward from the current directory to a `.git` directory or file, so you can
run it from any subdirectory.

## Install

Install the external requirements (requires `winget`) if they are not already
available:

```powershell
./Install-Requirements.ps1
```

Then install the helper scripts and PowerShell command:

```powershell
./Install-SecretsHelpers.ps1
```

This copies the helper scripts to `%LOCALAPPDATA%\secrets-helpers` and adds a `secrets`
function to `$PROFILE.CurrentUserAllHosts` for the current PowerShell edition. It is
idempotent and warns if `age`, `age-keygen`, or `rg` is missing. Restart PowerShell (or
run `. $PROFILE.CurrentUserAllHosts`) afterwards.

The scripts can also be run directly from a checkout (`./Encrypt-Secrets.ps1`, and so on);
both forms resolve the repository from the current directory.

## Commands

| Command | Purpose |
| --- | --- |
| `secrets init` | Creates the user-wide identity if absent and adds its public key to this repository's `.confidants` (creating the file if needed). |
| `secrets encrypt` | Encrypts every plaintext secrets file for all keys in `.confidants`. |
| `secrets decrypt` | Decrypts every ciphertext file using the user-wide identity. |
| `secrets help` | Shows command usage and a short description of each command. |

`secrets init` only needs to be run on a new machine (to create the identity) and in each
repository (to register its public key). All commands fail if there is no Git root.
Run `secrets` without a command to show the same help.

## Filenames

| Plaintext | Ciphertext |
| --- | --- |
| `table.secret.xlsx` | `table.secret.encrypted.xlsx` |
| `foo.secret` | `foo.secret.encrypted` |
| `archive.secret.tar.gz` | `archive.secret.encrypted.tar.gz` |
| `.env` | `.env.encrypted` |
| `.env.local` | `.env.encrypted.local` |

Discovery is recursive and uses `rg --files --hidden --no-ignore`, so hidden and
git-ignored plaintext is found while `.git` is excluded. Files that already have
`.encrypted` immediately after `.secret` or `.env` are treated as ciphertext, not
plaintext.

## Identity and confidants

Each user has one private age identity at `%APPDATA%\age\keys\identity.txt`, shared across
all repositories. It is created by `secrets init` if missing and is never written into a
repository. Back it up; without it you cannot decrypt anything encrypted to it.

Each repository has a tracked `.confidants` with one public `age1...` key per line
(`#` comments and blank lines are ignored). `secrets init` adds your public key only if it
is not already listed. To give another person access, add their public key to
`.confidants`, then run `secrets encrypt` with current plaintext and commit the updated
`.confidants` and ciphertext. Never put a private key in `.confidants`.

## Dependencies

- Windows PowerShell 5.1+ or PowerShell 7.
- [age](https://github.com/FiloSottile/age) >= 1.1 with `age` and `age-keygen` on `PATH`.
- [ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`) on `PATH`.

## Safety

- Encryption writes to a temporary file and replaces `<name>.secret.encrypted...` only
  after age succeeds, so a failed run never leaves truncated ciphertext. Plaintext is kept.
- Decryption writes to a temporary file and replaces the plaintext only on success.
  **Decryption overwrites local files marked `.secret` with the committed ciphertext**, so
  encrypt local edits before decrypting.
- Files are matched in your working tree, including git-ignored files. Review what will be
  encrypted before committing new ciphertext.
- Revoking access: remove the person's line from `.confidants`, re-encrypt with current
  plaintext, and commit. Old ciphertext in Git history remains readable by the removed key.
