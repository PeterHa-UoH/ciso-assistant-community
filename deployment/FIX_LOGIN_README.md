# Fix Login Redirect Issue - CISO Assistant on EC2

## Problem Summary

**Symptom**: Login button click doesn't redirect to dashboard after entering credentials.

**Root Cause**: The SvelteKit frontend sets authentication cookies with `secure: true`, which means browsers will ONLY send these cookies over HTTPS connections. Since the EC2 deployment runs on HTTP (port 80), the browser never sends the cookies back, causing `locals.user` to be undefined, which triggers a crash when trying to access `locals.user.is_third_party`.

**Evidence**:
- Backend API login returns 200 OK with valid tokens
- Frontend logs show: `TypeError: Cannot read properties of undefined (reading 'is_third_party')`
- After login, all API calls return 401 because user context is not set

## Solution

Change cookie settings from `secure: true` to `secure: false` in the login handler, rebuild the frontend, and restart the service.

## ⚠️ Important: Swap Memory Required

The frontend build requires **4GB of swap memory** (you experienced this before). The scripts below automatically handle this:
- Check current swap with `free -m`
- Create 4GB swap if needed (temporary)
- Build with `NODE_OPTIONS="--max-old-space-size=4096"`
- Clean up temporary swap after build completes

## How to Apply Fix

### Option 1: Run Full Script via AWS SSM (Recommended - Most Verbose)

1. **Upload the fix script to S3** (or copy directly via SSM):
   ```bash
   aws s3 cp fix-login-cookies-http.sh s3://your-bucket/
   ```

2. **Run via SSM Session Manager**:
   ```bash
   # Start SSM session
   aws ssm start-session --target i-YOUR-INSTANCE-ID
   
   # Download and run script
   cd /tmp
   aws s3 cp s3://your-bucket/fix-login-cookies-http.sh .
   chmod +x fix-login-cookies-http.sh
   sudo ./fix-login-cookies-http.sh
   ```

### Option 2: Run Script Directly in SSM Session

1. Start SSM session:
   ```bash
   aws ssm start-session --target i-YOUR-INSTANCE-ID
   ```

2. Copy the script content directly:
   ```bash
   sudo tee /tmp/fix-login-cookies-http.sh > /dev/null << 'EOF'
   [paste entire script content here]
   EOF
   
   sudo chmod +x /tmp/fix-login-cookies-http.sh
   sudo /tmp/fix-login-cookies-http.sh
   ```

### Option 3: Quick One-Liner with Swap Handling

Copy and paste this into your SSM session (handles 4GB swap automatically):

```bash
sudo bash << 'SCRIPT_END'
set -e
CURRENT_SWAP=$(free -m | awk '/^Swap:/ {print $2}')
SWAP_CREATED=false
if [ "$CURRENT_SWAP" -lt 4096 ]; then
    echo "Creating 4GB swap..."
    swapoff /swapfile 2>/dev/null || true
    dd if=/dev/zero of=/swapfile bs=1M count=4096 status=none
    chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
    SWAP_CREATED=true
fi
cd /opt/ciso-assistant/frontend
cp src/routes/\(authentication\)/login/+page.server.ts src/routes/\(authentication\)/login/+page.server.ts.backup-$(date +%Y%m%d-%H%M%S)
sed -i 's/secure: true/secure: false/g' src/routes/\(authentication\)/login/+page.server.ts
export NODE_OPTIONS="--max-old-space-size=4096"
pnpm build
[ "$SWAP_CREATED" = true ] && { swapoff /swapfile 2>/dev/null; rm -f /swapfile; }
systemctl restart ciso-frontend-node
echo "✅ Fix applied! Clear browser cache and try login."
SCRIPT_END
```

## What the Script Does

1. **Backs up** the original login file
2. **Replaces** all `secure: true` with `secure: false` in cookie settings
3. **Rebuilds** the frontend (pnpm build)
4. **Restarts** the ciso-frontend-node service
5. **Verifies** the service is running

## After Running the Fix

1. **Clear browser data** for your EC2 site:
   - Open DevTools (F12)
   - Application → Storage → Clear site data
   - Or use Incognito/Private browsing

2. **Test login**:
   - Navigate to `http://ec2-52-77-251-156.ap-southeast-1.compute.amazonaws.com`
   - Login with: `admin3@example.com` / `123456`
   - Should redirect to `/analytics` dashboard

3. **Verify in logs**:
   ```bash
   # Check frontend logs for errors
   sudo journalctl -u ciso-frontend-node -n 50 --no-pager
   
   # Should see successful redirects, no TypeError
   ```

## Rollback (If Needed)

The script creates a timestamped backup. To rollback:

```bash
# Find backup file
ls -la /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/*.backup*

# Restore backup (replace timestamp with actual)
sudo cp /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/+page.server.ts.backup-TIMESTAMP \
        /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/+page.server.ts

# Rebuild and restart
cd /opt/ciso-assistant/frontend
export NODE_OPTIONS="--max-old-space-size=2048"
sudo pnpm build
sudo systemctl restart ciso-frontend-node
```

## Technical Details

### Files Modified
- `/opt/ciso-assistant/frontend/src/routes/(authentication)/login/+page.server.ts`

### Changes Made
Changed 5 instances of cookie settings:
```typescript
// BEFORE
cookies.set('token', res.meta.access_token, {
    httpOnly: true,
    sameSite: 'lax',
    path: '/',
    secure: true  // ← PROBLEM: browser won't send over HTTP
});

// AFTER
cookies.set('token', res.meta.access_token, {
    httpOnly: true,
    sameSite: 'lax',
    path: '/',
    secure: false  // ← FIX: allows cookies over HTTP
});
```

This affects:
1. `token` cookie (access token)
2. `allauth_session_token` cookie (session token)
3. `show_first_login_modal` cookie (UI state)
4. MFA cookies (if MFA is enabled)

### Why This Happens

The `secure` flag in cookies:
- **secure: true** = Browser ONLY sends cookie over HTTPS (TLS/SSL)
- **secure: false** = Browser sends cookie over both HTTP and HTTPS

Your EC2 deployment uses:
- Caddy listening on port 80 (HTTP only)
- No TLS certificate configured
- Therefore, all connections are HTTP

When cookies are set with `secure: true` on HTTP, the browser accepts them but never sends them back, causing authentication to fail silently.

## Production Hardening (Future)

For production deployment, you should:

1. **Enable HTTPS** with a proper domain and TLS certificate:
   ```caddyfile
   yourdomain.com {
       reverse_proxy 127.0.0.1:3030
   }
   ```
   Caddy will automatically obtain Let's Encrypt certificates.

2. **Keep secure: true** once HTTPS is enabled

3. **Update backend .env**:
   ```
   CSRF_COOKIE_SECURE=True
   SESSION_COOKIE_SECURE=True
   CSRF_TRUSTED_ORIGINS=https://yourdomain.com
   ```

4. **Use environment variables** for cookie security settings in frontend

## Verification Commands

After applying the fix, verify with these commands:

```bash
# 1. Check if cookies have secure:false
sudo grep -n "secure:" /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/+page.server.ts

# 2. Check frontend service status
sudo systemctl status ciso-frontend-node

# 3. Check frontend logs for errors
sudo journalctl -u ciso-frontend-node -n 100 --no-pager | grep -i error

# 4. Test login via curl (should return 200 and set cookies)
curl -si http://localhost/api/_allauth/app/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin3@example.com","password":"123456"}' \
  | head -20

# 5. Check that cookies are being set (should see Set-Cookie headers)
```

## Support

If the fix doesn't work:
1. Check the script output for errors
2. Review frontend logs: `sudo journalctl -u ciso-frontend-node -n 100`
3. Review backend logs: `sudo journalctl -u ciso-backend -n 100`
4. Verify Caddy is running: `sudo systemctl status caddy`
5. Check browser DevTools → Network tab for cookie headers
