#!/usr/bin/env bash
set -e

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✓${NC} $*"; }
warn() { echo -e "${YELLOW}!${NC} $*"; }
die()  { echo -e "${RED}✗${NC} $*"; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$HOME/.local/bin/ente-krunner"

echo ""
echo "Installing Ente Auth KRunner plugin v1.0..."
echo ""

# ── Dependency checks ─────────────────────────────────────────────────────────
command -v python3 >/dev/null 2>&1 || die "python3 not found"
command -v ente-cli >/dev/null 2>&1 || die "ente-cli not found — install from https://github.com/ente-io/ente/tree/main/cli"
command -v wl-copy >/dev/null 2>&1 || warn "wl-copy not found — clipboard will not work (install wl-clipboard)"


if ! python3 -c "import gi; from gi.repository import GLib, Gio" >/dev/null 2>&1; then
    echo ""
    die "PyGObject (gi) not found or incomplete.
   Ubuntu/Debian:  sudo apt install python3-gi gir1.2-glib-2.0
   Arch/Manjaro:   sudo pacman -S python-gobject"
fi

if ! python3 -c "from cryptography.hazmat.primitives.ciphers.aead import AESGCM" >/dev/null 2>&1; then
    echo ""
    die "Python cryptography library not found.
   Ubuntu/Debian:  sudo apt install python3-cryptography
   Arch/Manjaro:   sudo pacman -S python-cryptography"
fi

ok "Dependencies OK"

# ── Create directories ────────────────────────────────────────────────────────
mkdir -p "$HOME/.local/bin"
mkdir -p "$HOME/.local/share/krunner/dbusplugins"
mkdir -p "$HOME/.local/share/kservices5"
mkdir -p "$HOME/.local/share/dbus-1/services"
mkdir -p "$HOME/.config/systemd/user"

# ── Install files ─────────────────────────────────────────────────────────────
install -m 755 "$SCRIPT_DIR/ente-krunner" "$BIN"
ok "Installed $BIN"

install -m 644 "$SCRIPT_DIR/ente-auth.desktop" \
    "$HOME/.local/share/krunner/dbusplugins/ente-auth.desktop"
install -m 644 "$SCRIPT_DIR/ente-auth.desktop" \
    "$HOME/.local/share/kservices5/ente-auth.desktop"
ok "Installed KRunner desktop file"

# D-Bus service file — Exec path must be absolute and user-specific
cat > "$HOME/.local/share/dbus-1/services/org.kde.runners.ente.service" <<EOF
[D-BUS Service]
Name=org.kde.runners.ente
Exec=$BIN
EOF
ok "Installed D-Bus service file"

# systemd user service
cat > "$HOME/.config/systemd/user/ente-krunner.service" <<EOF
[Unit]
Description=Ente Auth KRunner plugin v1.0
After=graphical-session.target

[Service]
ExecStart=$BIN
Restart=on-failure
RestartSec=3

[Install]
WantedBy=graphical-session.target
EOF
ok "Installed systemd user service"

# ── Enable & start ────────────────────────────────────────────────────────────

# Reload D-Bus first so the activation file is registered before the service starts
if dbus-send --session --dest=org.freedesktop.DBus / \
       org.freedesktop.DBus.ReloadConfig 2>/dev/null; then
    ok "D-Bus reloaded"
else
    warn "D-Bus reload failed — you may need to log out and back in"
fi

systemctl --user daemon-reload
systemctl --user enable --now ente-krunner.service
ok "Service enabled and started"

# Restart KRunner
if systemctl --user is-active plasma-krunner.service >/dev/null 2>&1; then
    systemctl --user restart plasma-krunner.service
    ok "KRunner restarted"
else
    warn "KRunner not running via systemd — restart it manually or re-login"
fi

echo ""
echo -e "${GREEN}Done!${NC} Open KRunner and type  e <service>  to get a 2FA code."
echo "      Example:  e bitdefender"
echo ""
echo "Note: run 'ente-cli account add' first if you haven't set up ente-cli yet."
echo ""
