#!/bin/bash
# One-liner version with swap handling for SSM execution
# Run with: sudo bash fix-login-one-liner.sh

set -e

echo "🔧 CISO Assistant - Quick Login Fix with Swap Handling"
echo "======================================================="

# Check swap
CURRENT_SWAP=$(free -m | awk '/^Swap:/ {print $2}')
SWAP_CREATED=false

if [ "$CURRENT_SWAP" -lt 4096 ]; then
    echo "📦 Creating 4GB swap for build..."
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
    dd if=/dev/zero of=/swapfile bs=1M count=4096 status=none
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
    swapon /swapfile
    SWAP_CREATED=true
    echo "✓ Swap created: $(free -m | awk '/^Swap:/ {print $2}')MB"
fi

# Apply fix
cd /opt/ciso-assistant/frontend
echo "📝 Backing up and patching login file..."
cp src/routes/\(authentication\)/login/+page.server.ts src/routes/\(authentication\)/login/+page.server.ts.backup-$(date +%Y%m%d-%H%M%S)
sed -i 's/secure: true/secure: false/g' src/routes/\(authentication\)/login/+page.server.ts
echo "✓ Patched $(grep -c 'secure: false' src/routes/\(authentication\)/login/+page.server.ts) cookie settings"

# Build
echo "🔨 Building frontend (this takes 3-5 minutes)..."
export NODE_OPTIONS="--max-old-space-size=4096"
if pnpm build; then
    echo "✓ Build successful"
else
    echo "❌ Build failed - restoring backup"
    cp src/routes/\(authentication\)/login/+page.server.ts.backup-* src/routes/\(authentication\)/login/+page.server.ts
    [ "$SWAP_CREATED" = true ] && { swapoff /swapfile 2>/dev/null; rm -f /swapfile; }
    exit 1
fi

# Cleanup swap
if [ "$SWAP_CREATED" = true ]; then
    echo "🧹 Removing temporary swap..."
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
    echo "✓ Swap cleaned up"
fi

# Restart service
echo "🔄 Restarting frontend service..."
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo ""
    echo "✅ Fix applied successfully!"
    echo ""
    echo "Next steps:"
    echo "  1. Clear browser cache/cookies"
    echo "  2. Login with: admin3@example.com / 123456"
    echo "  3. Should redirect to /analytics"
else
    echo "❌ Service failed to start - check logs:"
    echo "   sudo journalctl -u ciso-frontend-node -n 50"
    exit 1
fi
