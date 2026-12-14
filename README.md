# minecraft-pack

Packwiz modpack for the family Fabric Minecraft server (Minecraft `1.21.11`, Fabric Loader `0.20.1`).

Every mod change lands as a pull request proved on the preview server before merge to `main`.
Panel-managed server configuration (`server.properties`, `ops.json`, `whitelist.json`, worlds) stays outside this pack.

Players sync the pack's client-required mods directly from the public GitHub mirror of `main` (`max-LN-C168 A`):

```
https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/pack.toml
```

## Player setup (Modrinth App — Linux, macOS, Windows)

### 1. Create a clean Fabric instance

In **Modrinth App**, create a new **Custom** instance:

- **Loader:** Fabric
- **Minecraft version:** `1.21.11`
- **Fabric Loader version:** `0.20.1`

> Start from a **clean Fabric instance** rather than layering on a pre-built modpack like Fabulously Optimized. Pre-built packs bundle their own copies of `fabric-api`, `lithium`, `ferrite-core`, and `cloth-config`, which collide with the versions synced by this pack.
>
> You can still install any personal client-side mods you like (Sodium, Iris, Xaero's Minimap / World Map, Litematica, shaders, resource packs) — `packwiz-installer` only updates the mods listed in this pack and leaves your own mods untouched.

Tip: Launch the empty instance once (or let Modrinth App download Java 21) so Modrinth App's bundled Java 21 JRE is available to the setup script.

### 2. Install the verified packwiz jars and run the first sync

The setup scripts download the pinned `packwiz-installer-bootstrap.jar` (v0.0.3) and `packwiz-installer.jar` (v0.5.14), verify both SHA-256 checksums before moving them into your instance directory, run an initial `-s client` sync, and print the exact Pre-launch hook command for your machine.

**Linux:**

```bash
curl -fsSLO https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/scripts/setup-client.sh
bash setup-client.sh --dir "$HOME/.local/share/ModrinthApp/profiles/<InstanceName>"
```

**macOS:**

```bash
curl -fsSLO https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/scripts/setup-client.sh
bash setup-client.sh --dir "$HOME/Library/Application Support/ModrinthApp/profiles/<InstanceName>"
```

**Windows (PowerShell):**

```powershell
Invoke-WebRequest -Uri https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/scripts/setup-client.ps1 -OutFile setup-client.ps1
powershell -ExecutionPolicy Bypass -File .\setup-client.ps1 -InstanceDir "$env:APPDATA\ModrinthApp\profiles\<InstanceName>"
```

<details>
<summary>Manual install (without running the setup script)</summary>

1. Download both pinned jars into your Modrinth App instance folder (you can open it via **Instance Settings → Open folder**):
   - `packwiz-installer-bootstrap.jar` v0.0.3: `https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar`
     - SHA-256: `a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c`
   - `packwiz-installer.jar` v0.5.14: `https://github.com/packwiz/packwiz-installer/releases/download/v0.5.14/packwiz-installer.jar`
     - SHA-256: `c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598`
2. Verify both checksums (`sha256sum` on Linux, `shasum -a 256` on macOS, `Get-FileHash -Algorithm SHA256` on Windows).
3. Run once inside the instance directory:
   ```
   <absolute-path-to-java> -jar packwiz-installer-bootstrap.jar -g --bootstrap-no-update -s client https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/pack.toml
   ```

</details>

### 3. Paste the Pre-launch hook in Modrinth App

1. Open your instance in Modrinth App and go to **Instance Settings → Launch Hooks**.
2. Enable **Custom launch hooks** if needed, then paste the **Modrinth App** 1-line command printed by the setup script into **Pre-launch**.

Why the command uses an absolute Java path (no `~` or `$ENV`, and forward slashes on Windows): Modrinth App runs the Pre-launch hook with the instance directory as its working directory and splits arguments with `shlex` without shell expansion.

### 4. Click Play

Every time you click **Play**, `packwiz-installer` checks `pack.toml` and syncs only the client-side mods before Minecraft starts (~1–2 seconds when already up to date).

### Prism Launcher

If you use **Prism Launcher** instead of Modrinth App:

1. Create a clean Fabric `1.21.11` (Loader `0.20.1`) instance and run the same setup script pointing `--dir` / `-InstanceDir` at your Prism instance's `.minecraft` folder.
2. Open **Edit Instance → Settings → Custom Commands**, enable **Custom Commands**, and paste the **Prism Launcher** line printed by the script into **Pre-launch command**:
   ```
   "$INST_JAVA" -jar packwiz-installer-bootstrap.jar -g --bootstrap-no-update -s client https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/pack.toml
   ```

## Server bootstrap

Pinned installer jars (placed in the server root alongside `start-packwiz.sh`):

- `packwiz-installer-bootstrap.jar` v0.0.3 — SHA-256 `a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c`
- `packwiz-installer.jar` v0.5.14 — SHA-256 `c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598`

Pelican's Java entrypoint evaluates `STARTUP` through `eval echo`, so `&&` cannot be written directly in the panel startup string. Instead, `STARTUP` invokes `scripts/start-packwiz.sh`:

```
bash start-packwiz.sh <pack-url|@packwiz-url.txt> java ... -jar {{SERVER_JARFILE}} nogui
```

`start-packwiz.sh` runs `packwiz-installer-bootstrap.jar -g --bootstrap-no-update -s server <url>` with `set -euo pipefail` (logging to `logs/packwiz-last.log`) and only calls `exec "$@"` if sync succeeds. A failed sync exits non-zero and prevents Minecraft from starting.
