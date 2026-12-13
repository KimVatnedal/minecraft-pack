# Review bar for minecraft-pack pull requests

Every reviewer of a `minecraft-pack` PR reads this file and `AGENTS.md` first. Review only; do not edit or push commits.

## What to check

- **Acceptance criteria & preview proof:** mod changes include preview boot evidence (`logs/packwiz-last.log`, Fabric mod count, `Done (...)`, zero new errors, `minecraft.ts diff`). Docs/script changes meet their card ACs.
- **Packwiz index integrity:** `index.toml` hash matches `pack.toml`, every `mods/*.pw.toml` has a valid SHA-512 hash and Modrinth (or approved pinned URL) source, and `.packwizignore` keeps docs and `scripts/` out of `index.toml`.
- **Mod side safety:** no `server`-only tag breaks a client dependency, no `client`-only mod breaks server boot, and `mcpfabric` is never added to the pack (`ISC-15`, `max-LN-C153 B`).
- **Bootstrap safety (when `scripts/start-packwiz.sh` changes):** `set -euo pipefail` remains intact, `--bootstrap-no-update` stays set, failed sync exits non-zero before `exec "$@"`, and `bash -n scripts/start-packwiz.sh` passes.
- **Version discipline:** `[versions].minecraft` is not changed without an explicit owner ruling (`ISC-22`).
- **Privacy and security:** no secrets, keys, tokens, personal identifiers, internal IPs, or internal hostnames anywhere in the diff (the repo is readable without login on LAN Forgejo).
- **Scope discipline:** the diff does what was asked and nothing more. Skip style preferences unless they hide a bug.

## Severity tags

Every finding gets one tag:

- **Important:** a bug, broken pack integrity, missing preview proof on a mod change, privacy leak, or broken rule from `AGENTS.md`. Blocks the merge.
- **Nit:** a minor issue. Never blocks.
- **Pre-existing:** an issue already on `main`. Log it; never blocks this PR.

## Proof for an Important finding

An Important finding carries the exact command you ran and the observed output next to the expected output (for example, `packwiz refresh` diff, `grep index.toml`, `bash -n`, or a secret-scan hit). A finding without a run is Nit or an unproven risk under the verdict.

## Verdict

End the review with one line: `Verdict: MERGE` or `Verdict: FIX (n Important)`.
