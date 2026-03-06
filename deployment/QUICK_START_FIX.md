# 🚀 QUICK START - Fix Login Issue (Copy & Paste)

## Problem
Login button doesn't redirect. User stays on login page.

## Root Cause
Cookies set with `secure: true` won't work on HTTP. Need `secure: false`.

## ⚡ FASTEST FIX - Copy This Into SSM

Connect to EC2 via SSM, then paste this entire block:

```bash
sudo bash << 'SCRIPT_END'
set -e
echo "🔧 Fixing CISO Assistant login cookies..."

# Check and create swap if needed (build needs 4GB)
CURRENT_SWAP=$(free -m | awk '/^Swap:/ {print $2}')
SWAP_CREATED=false
if [ "$CURRENT_SWAP" -lt 4096 ]; then
    echo "📦 Creating 4GB swap for build (3-5 min)..."
    swapoff /swapfile 2>/dev/null || true
    dd if=/dev/zero of=/swapfile bs=1M count=4096 status=none
    chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
    SWAP_CREATED=true
    echo "✓ Swap created: $(free -m | awk '/^Swap:/ {print $2}')MB"
fi

# Apply fix
cd /opt/ciso-assistant/frontend
echo "📝 Patching login cookies..."
cp src/routes/\(authentication\)/login/+page.server.ts src/routes/\(authentication\)/login/+page.server.ts.backup-$(date +%Y%m%d-%H%M%S)
sed -i 's/secure: true/secure: false/g' src/routes/\(authentication\)/login/+page.server.ts
echo "✓ Patched $(grep -c 'secure: false' src/routes/\(authentication\)/login/+page.server.ts) cookie settings"

# Build frontend
echo "🔨 Building frontend (3-5 minutes)..."
export NODE_OPTIONS="--max-old-space-size=4096"
if pnpm build; then
    echo "✓ Build successful"
else
    echo "❌ Build failed"
    [ "$SWAP_CREATED" = true ] && { swapoff /swapfile 2>/dev/null; rm -f /swapfile; }
    exit 1
fi

# Cleanup swap
if [ "$SWAP_CREATED" = true ]; then
    echo "🧹 Cleaning up temporary swap..."
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
fi

# Restart service
echo "🔄 Restarting frontend..."
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo ""
    echo "✅ FIX APPLIED SUCCESSFULLY!"
    echo ""
    echo "📌 Next steps:"
    echo "   1. Clear browser cache/cookies for your EC2 site"
    echo "   2. Try login: admin3@example.com / 123456"
    echo "   3. Should redirect to /analytics"
    echo ""
else
    echo "❌ Service failed - check logs:"
    echo "   sudo journalctl -u ciso-frontend-node -n 50"
    exit 1
fi
SCRIPT_END
```

## That's It!

The script:
- ✅ Creates 4GB swap automatically (remembers your previous issue)
- ✅ Backs up original file
- ✅ Patches cookie settings
- ✅ Builds frontend with proper memory
- ✅ Cleans up temporary swap
- ✅ Restarts service

## After Running

1. **Clear browser cache** (important!):
   - Press F12 → Application → Clear site data
   - Or use Incognito/Private mode

2. **Login**: `admin3@example.com` / `123456`

3. **Should work!** Redirects to `/analytics`

## If It Fails

Check logs:
```bash
# Frontend logs
sudo journalctl -u ciso-frontend-node -n 100 --no-pager

# Backend logs  
sudo journalctl -u ciso-backend -n 100 --no-pager

# Service status
sudo systemctl status ciso-frontend-node
```

## Alternative: Use Full Script

If you want more detailed output and error handling, use:
- `fix-login-cookies-http.sh` (verbose with colors)
- `fix-login-one-liner.sh` (compact version)

Both are in the same directory and handle swap automatically.

## Rollback

```bash
# Find backup
ls -la /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/*.backup*

# Restore (replace TIMESTAMP)
sudo cp /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/+page.server.ts.backup-TIMESTAMP \
        /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/+page.server.ts

# Rebuild
cd /opt/ciso-assistant/frontend
export NODE_OPTIONS="--max-old-space-size=4096"
sudo pnpm build
sudo systemctl restart ciso-frontend-node
```

## Technical Details

Changed 5 cookie settings from `secure: true` to `secure: false`:
- `token` (access token)
- `allauth_session_token` (session)
- `show_first_login_modal` (UI state)
- MFA cookies (if enabled)

This allows cookies to work over HTTP connections (your current setup).

For production: Enable HTTPS with domain + TLS, then keep `secure: true`.
