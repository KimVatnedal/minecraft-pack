# minecraft-pack

Packwiz modpack for the family Fabric Minecraft server (Minecraft 1.21.11, Fabric Loader 0.20.1).

Every mod change lands as a pull request proved on the preview server before merge to `main`.
Panel-managed server configuration (`server.properties`, `ops.json`, `whitelist.json`, worlds) stays outside this pack.

## Server bootstrap

Pinned installer jars (placed in the server root alongside `start-packwiz.sh`):

- `packwiz-installer-bootstrap.jar` v0.0.3 — SHA-256 `a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c`
- `packwiz-installer.jar` v0.5.14 — SHA-256 `c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598`

Pelican's Java entrypoint evaluates `STARTUP` through `eval echo`, so `&&` cannot be written directly in the panel startup string. Instead, `STARTUP` invokes `scripts/start-packwiz.sh`:

```
bash start-packwiz.sh <pack-url|@packwiz-url.txt> java ... -jar {{SERVER_JARFILE}} nogui
```

`start-packwiz.sh` runs `packwiz-installer-bootstrap.jar -g --bootstrap-no-update -s server <url>` with `set -euo pipefail` (logging to `logs/packwiz-last.log`) and only calls `exec "$@"` if sync succeeds. A failed sync exits non-zero and prevents Minecraft from starting.
