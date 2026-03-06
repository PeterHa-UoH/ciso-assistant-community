# 🔥 FINAL FIX - CSRF Token Cookie in Frontend Hooks

## Problem Found!
There's ANOTHER `secure: true` in `hooks.server.ts` that sets the CSRF token cookie. This is different from the login cookies we already fixed!

## Location
File: `/opt/ciso-assistant/frontend/src/hooks.server.ts`
Line: ~20

```typescript
event.cookies.set('csrftoken', csrfToken, {
    secure: true  // ← THIS ONE!
});
```

## ⚡ QUICK FIX - Copy This Into SSM

```bash
sudo bash << 'SCRIPT_END'
set -e
echo "🔧 Fixing CSRF Token Cookie in hooks.server.ts..."

cd /opt/ciso-assistant/frontend

# Backup
cp src/hooks.server.ts src/hooks.server.ts.backup-$(date +%Y%m%d-%H%M%S)

# Fix the csrftoken cookie secure flag
sed -i '/event.cookies.set.*csrftoken/,/});/s/secure: true/secure: false/' src/hooks.server.ts

echo "✓ Patched hooks.server.ts"

# Check swap
CURRENT_SWAP=$(free -m | awk '/^Swap:/ {print $2}')
SWAP_CREATED=false
if [ "$CURRENT_SWAP" -lt 4096 ]; then
    echo "Creating 4GB swap..."
    swapoff /swapfile 2>/dev/null || true
    dd if=/dev/zero of=/swapfile bs=1M count=4096 status=none
    chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
    SWAP_CREATED=true
fi

# Build
echo "🔨 Building frontend (3-5 min)..."
export NODE_OPTIONS="--max-old-space-size=4096"
pnpm build

# Cleanup
[ "$SWAP_CREATED" = true ] && { swapoff /swapfile 2>/dev/null; rm -f /swapfile; }

# Restart
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo ""
    echo "✅ CSRF Token Cookie Fixed!"
    echo ""
    echo "📌 NOW DO THIS:"
    echo "   1. Clear browser cookies/cache (CRITICAL!)"
    echo "   2. Try login again"
    echo "   3. Should work this time!"
else
    echo "❌ Frontend failed"
    exit 1
fi
SCRIPT_END
```

## Why This Happened

We fixed the **login cookies** (token, session_token) but missed the **CSRF token cookie** that gets set in the hooks middleware. Both need `secure: false` for HTTP.

## After Running

1. **Clear browser cookies/cache** (do this EVERY time!)
2. **Navigate to**: http://13.251.14.119
3. **Login**: admin3@example.com / 123456
4. **Should work!**

## What We've Fixed So Far

1. ✅ Login cookies (token, session_token) - `secure: false`
2. ✅ Backend CSRF config (ALLOWED_HOSTS, CSRF_TRUSTED_ORIGINS)
3. ✅ CSRF token cookie in hooks.server.ts - `secure: false` ← **THIS FIX**

This should be the final fix needed!
