#!/bin/bash
# Builds asprin-os.iso: a Debian live system that boots straight into
# Asprin OS (asprin-os.html) full screen in Chromium.
#
# Requirements:
#   - A Debian or Ubuntu x86_64 computer with sudo rights
#   - Internet access and about 10 GB of free disk space
#   - asprin-os.html in the same folder as this script
#
# Usage:  bash build-asprin-iso.sh
# Output: asprin-os.iso in the same folder

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
HTML="$HERE/asprin-os.html"
WORK="$HERE/asprin-live"
OUT="$HERE/asprin-os.iso"

if [ ! -f "$HTML" ]; then
  echo "Error: $HTML not found. Put asprin-os.html next to this script." >&2
  exit 1
fi

echo "==> Installing live-build"
sudo apt-get update
sudo apt-get install -y live-build

echo "==> Preparing build folder"
sudo rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

echo "==> Configuring live system (Debian bookworm, amd64)"
lb config \
  --distribution bookworm \
  --archive-areas "main contrib non-free non-free-firmware" \
  --architectures amd64 \
  --binary-images iso-hybrid \
  --debian-installer none \
  --iso-volume "AsprinOS" \
  --iso-application "Asprin OS" \
  --bootappend-live "boot=live quiet"

echo "==> Adding packages"
mkdir -p config/package-lists
cat > config/package-lists/asprin.list.chroot <<'EOF'
xserver-xorg
xinit
lightdm
openbox
chromium
fonts-inter
fonts-dejavu-core
EOF

echo "==> Adding Asprin OS files"
mkdir -p config/includes.chroot/opt/asprin
cp "$HTML" config/includes.chroot/opt/asprin/asprin-os.html

# Log the live user in automatically (live user is "user" in Debian live)
mkdir -p config/includes.chroot/etc/lightdm/lightdm.conf.d
cat > config/includes.chroot/etc/lightdm/lightdm.conf.d/50-asprin.conf <<'EOF'
[Seat:*]
autologin-user=user
autologin-user-timeout=0
user-session=openbox
EOF

# Openbox starts Chromium full screen with the OS page
mkdir -p config/includes.chroot/etc/xdg/openbox
cat > config/includes.chroot/etc/xdg/openbox/autostart <<'EOF'
xset s off
xset -dpms
xset s noblank
chromium --kiosk --noerrdialogs --disable-infobars --no-first-run \
  --disable-session-crashed-bubble --disable-translate \
  file:///opt/asprin/asprin-os.html &
EOF

# Make sure the autostart script is executable after the build
mkdir -p config/hooks/normal
cat > config/hooks/normal/0100-asprin-perms.hook.chroot <<'EOF'
#!/bin/sh
chmod +x /etc/xdg/openbox/autostart
EOF
chmod +x config/hooks/normal/0100-asprin-perms.hook.chroot

echo "==> Building the ISO (this takes a while)"
sudo lb build

if [ -f live-image-amd64.hybrid.iso ]; then
  cp live-image-amd64.hybrid.iso "$OUT"
  echo "==> Done: $OUT"
  echo "Write it to a USB stick (e.g. with Balena Etcher or 'dd') or test it in a VM."
else
  echo "Build finished but no ISO was found in $WORK. Check the log above." >&2
  exit 1
fi
