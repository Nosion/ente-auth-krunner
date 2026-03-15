# ente-krunner v1.0

A KRunner plugin for KDE Plasma that lets you fetch TOTP 2FA codes from [Ente Auth](https://ente.io/auth/) directly from the KRunner launcher.

## Usage

Open KRunner (`Alt+Space`) and type `e <service>`:

```
e bit       → BitDefender code
e git       → Github code
e micro     → Microsoft code
```

The subtext shows the service name, account, and how many seconds until the code expires. Pressing Enter copies the code to clipboard. If a code has less than 2 seconds left, the next code is shown automatically.

## How it works

1. When you type `e <query>`, KRunner calls the plugin over D-Bus
2. The plugin runs `ente-cli export` which downloads and decrypts your vault to `/run/user/$UID/ente_auth.txt` (tmpfs — RAM only, never touches disk)
3. Each TOTP secret is immediately encrypted with a per-session AES-256-GCM key and the plaintext reference dropped
4. The file is zeroed and deleted
5. The TOTP code is computed by briefly decrypting the secret into a zeroed bytearray
6. Pressing Enter copies the fresh code to clipboard via `wl-copy` (Wayland) or `xclip` (X11)

Secrets are cached in encrypted form for 5 minutes (configurable via `CACHE_TTL`) so subsequent queries are near-instant (~2ms) without re-exporting. After the TTL expires the plugin re-exports automatically.

The plugin runs as a persistent background service (systemd user service) and is activated on demand by D-Bus when KRunner calls it.

## Requirements

- KDE Plasma 6
- [`ente-cli`](https://github.com/ente-io/ente/tree/main/cli) — configured with `ente-cli account add` (select app type: **auth**)
- `python3-gi` (PyGObject)
- `python3-cryptography`
- `wl-clipboard` (Wayland) or `xclip` (X11)

## Installation

```sh
./install.sh
```

The script checks dependencies, installs the plugin, registers it with KRunner and D-Bus, and starts the systemd user service. It also configures the ente-cli export directory to `/run/user/$UID/` (tmpfs) automatically.

**First time setup** — if you haven't configured `ente-cli` yet:

```sh
ente-cli account add
# Enter your Ente email, password, and 2FA code
# Select app type: auth
# Export directory will be configured automatically by the plugin
```

## Security

| Concern | Mitigation |
|---------|------------|
| Plaintext file on disk | Exported to tmpfs (`/run/user/$UID/`) — never touches disk |
| File lingers after reading | Overwritten with zeros, then deleted |
| Secrets in process memory | Encrypted with AES-256-GCM using a random per-session key |
| Session key swapped to disk | Key is mlocked (pinned in RAM) |
| Plaintext during TOTP computation | Decrypted into a `bytearray`, zeroed immediately after use |
| Secret exposed over D-Bus | Match IDs are random opaque tokens, not the secrets themselves |
| Swap / hibernation | Use encrypted swap to fully mitigate |
| Python string interning | Python strings are immutable and cannot be truly zeroed; the AES encryption step is the primary guard once the file is read |
