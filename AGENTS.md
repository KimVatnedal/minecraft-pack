# Agent rules for minecraft-pack

These are the standing rules for any agent working in this repository, whatever model or vendor runs it. Your brief adds the task. Where the brief and this file disagree, ask the owner.

## What the repo is

Packwiz modpack for the family's Fabric Minecraft server (currently Minecraft `1.21.11`, Fabric Loader `0.20.1`). Both the preview box and prod pull `pack.toml` over anonymous LAN HTTP on every start (`max-LN-C154 A`). Every mod change lands as a pull request proved on the preview server before merge to `main`.

## Repository layout

- `pack.toml`: pack metadata, Minecraft and Fabric versions, and SHA-256 hash of `index.toml`.
- `index.toml`: packwiz file index; must list ONLY the mod metadata files under `mods/` (never docs or helper scripts).
- `mods/*.pw.toml`: one Modrinth (or pinned URL) metadata file per mod, carrying `filename`, `side` (`server`, `client`, or `both`), download URL, and SHA-512 hash.
- `scripts/start-packwiz.sh`: Pelican server startup wrapper (`set -euo pipefail`, logs to `logs/packwiz-last.log`, calls `exec "$@"` only if sync exits 0).
- `.packwizignore`: excludes repo docs and `scripts/` so `packwiz-installer` never copies them into Minecraft server or client directories.
- `README.md`: pinned `packwiz-installer-bootstrap.jar` (v0.0.3) and `packwiz-installer.jar` (v0.5.14) SHA-256 checksums and startup usage.

Panel-managed server files (`server.properties`, `ops.json`, `whitelist.json`, worlds, and preview-only MCPFabric) stay outside this repo.

## Gates before any push

Run all checks locally and push only when they pass:

```sh
packwiz refresh
test "$(grep -c '^\[\[files\]\]' index.toml)" -eq "$(ls -1 mods/*.pw.toml | wc -l)"
! grep -E 'README|AGENTS|CLAUDE|REVIEW|scripts' index.toml
bash -n scripts/start-packwiz.sh
! rg -n -g '!AGENTS.md' -e '\b(10\.[0-9]{1,3}|192\.168)\.[0-9]{1,3}\.[0-9]{1,3}\b|\.(home\.arpa|ts\.net)\b|\b(pacc|papp)_[A-Za-z0-9]+' .
```

For any mod add/remove/update PR:
- Prove the branch on the preview box first (`minecraft.ts logs preview`, `minecraft.ts status preview`, `minecraft.ts diff`) and include the boot evidence (loaded mod count, `Done (...)`, zero new errors) in the PR body.
- Never modify `pack.toml` `[versions].minecraft` automatically; Minecraft version bumps are reported as blockers first (`ISC-22`).
- Never add `mcpfabric` to this pack (MCPFabric is preview-only, `max-LN-C153 B`, `ISC-15`).

## Mod side rules

- `side = "server"` is installed on servers (`-s server`) and skipped on player clients. Use it for mods that declare `"environment": "server"` in `fabric.mod.json` (currently `servux`, `view-distance-fix`).
- `side = "both"` is installed on both servers and clients. Check `fabric.mod.json` `depends` before switching a mod from `both` to `server` (for example, `biomeswevegone` requires `ohthetreesyoullgrow` on the client even though Modrinth lists `client_side = unsupported`).

## Server bootstrap rule

Pelican's `ptero-eggs/yolks` Java entrypoint parses `STARTUP` via `eval echo "$(cat -)"`, which breaks raw `&&`. Keep `scripts/start-packwiz.sh` free of shell operators in the panel `STARTUP` string, pinned with `--bootstrap-no-update`, and failing closed (`set -euo pipefail`) so a failed sync stops Minecraft from starting (`ISC-18`).

## Privacy and security

This repository is public (readable without login) on the LAN Forgejo instance. Never commit secrets, API keys, tokens, player data, personal identifiers, internal IP addresses, or internal hostnames anywhere in files, commits, or PR descriptions.

## Commits and PRs

- Keep commits small and ordered. Add no co-author trailer.
- Name the Its a Plan card in the PR body as `Fixes LW-<n>` when a card tracks the work.
- Open the PR against `main`, assign `kim`, and request review from `kim`.
- Never merge your own PR and never push directly to `main`.
- Prod restarts after a merged pack PR run only with zero players online (`max-LN-C155 B`).

## Rulings

Owner decisions carry a ruling code (`max-LN-C<n> X`). Cite the code when a change follows a ruling. If a change needs a decision no ruling covers (such as changing prod's startup wrapper or bumping the Minecraft version), stop and ask.

## Review

Reviewers follow `REVIEW.md`.
