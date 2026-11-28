# Repository secrets with age

This repo keeps plaintext `*.secret` files on each developer's machine (they are already
git-ignored) and commits only age ciphertext next to them: `foo.secret` -> `foo.secret.encrypted`.
Both files stay on disk; nothing is deleted.

## Files

| Path | Purpose |
| --- | --- |
| `recipients.txt` | **Tracked.** One public `age1...` key per line; `#` comments and blank lines ignored. No private keys. |
| `init-age-recipient.ps1` | Creates a local age identity and appends its public key to `recipients.txt`. |
| `encrypt-secrets.ps1` | Encrypts every `*.secret` file for all recipients. |
| `decrypt-secrets.ps1` | Decrypts every `*.secret.encrypted` file with the local identity. |

Private identities live outside the repo at `%APPDATA%\age\keys\<repo-folder>.txt`
(here: `...\age\keys\empty.txt`). Pass `-IdentityPath <file>` to either the init or the
decrypt script to use a different location. The identity is never copied into the repo.

## Dependencies and assumptions

- Windows PowerShell 5.1+ (or PowerShell 7).
- [age](https://github.com/FiloSottile/age) >= 1.1 with `age` and `age-keygen` on `PATH`.
- [ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`) on `PATH`. Discovery runs
  `rg --files --hidden --no-ignore` so git-ignored plaintext is still found, while `.git`
  is excluded.
- `.secret` files are plaintext of your choosing; ciphertext is always
  `<same path>.encrypted` (no `.age` extension).
- Each person needs their own identity; there is no shared private key in the repo.

## First-time setup (new member)

```powershell
# Creates %APPDATA%\age\keys\<repo-folder>.txt and appends your public key to recipients.txt
./init-age-recipient.ps1

# Or with a custom identity location:
./init-age-recipient.ps1 -IdentityPath D:\keys\empty.txt
```

The script prints your public key. If you cannot edit `recipients.txt` yourself, send the
`age1...` key to an existing member, who adds it with `./init-age-recipient.ps1`'s output
(or by pasting the line), commits, and re-encrypts.

Then get the ciphertext (from `git pull`) and decrypt:

```powershell
./decrypt-secrets.ps1
./decrypt-secrets.ps1 -IdentityPath D:\keys\empty.txt
```

## Adding a member (existing member)

1. New member runs `./init-age-recipient.ps1` and sends you their `age1...` public key.
2. Add that key on its own line in `recipients.txt` (comment lines optional; duplicates are
   harmless but unnecessary - `init-age-recipient.ps1` skips keys already listed).
3. Make sure your local `*.secret` plaintext is current (`./decrypt-secrets.ps1` first if
   unsure), then re-encrypt for everyone:
   ```powershell
   ./encrypt-secrets.ps1
   ```
4. Commit `recipients.txt` and the updated `*.secret.encrypted` files.

There is no separate re-encryption script: `encrypt-secrets.ps1` always encrypts for all
keys currently in `recipients.txt`.

## Day-to-day workflow

```powershell
# after editing plaintext
./encrypt-secrets.ps1

# after pulling new ciphertext
./decrypt-secrets.ps1
```

- Encryption writes to a temporary file, then replaces `<file>.encrypted` only if age
  succeeded, so a failed run never leaves truncated ciphertext.
- Decryption writes to a temporary file and replaces the plaintext only on success.
  Running it overwrites local `*.secret` content with the committed ciphertext, so
  encrypt local edits first.
- Revoking someone: remove their line from `recipients.txt`, run `./encrypt-secrets.ps1`
  with the current plaintext, and commit the re-encrypted files (the old ciphertext in
  history remains readable by the removed key).
