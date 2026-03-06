# CSRF Cookie Secure Flag Fix for HTTP Access

## Problem
Cookies are being rejected because they're marked as "secure" but you're accessing over HTTP (not HTTPS):
```
Cookie "csrftoken" was rejected because non-HTTPS cookies cannot be "secure"
Cookie "token" was rejected
Cookie "allauth_session_token" was rejected
```

## Root Cause
Django's security settings default to requiring HTTPS for cookies in production mode, but you're accessing the application over HTTP.

## Solution: Complete Fix Script

Upload and run the comprehensive fix script on EC2:

```bash
# Upload the fix script
scp COMPLETE-CSRF-FIX.sh ec2-user@13.251.15.11:~/

# Run it on EC2
ssh ec2-user@13.251.15.11
sudo ~/COMPLETE-CSRF-FIX.sh
```

## What the Script Does

1. **Adds .env loading to settings.py**
   - Ensures Django reads environment variables from `.env` file

2. **Adds cookie security settings to settings.py**
   - `CSRF_COOKIE_SECURE` - read from environment
   - `SESSION_COOKIE_SECURE` - read from environment
   - `SECURE_SSL_REDIRECT` - read from environment
   - `CSRF_COOKIE_SAMESITE` - set to "Lax"
   - `SESSION_COOKIE_SAMESITE` - set to "Lax"

3. **Updates .env with HTTP-safe values**
   ```
   CSRF_COOKIE_SECURE=False
   SESSION_COOKIE_SECURE=False
   SECURE_SSL_REDIRECT=False
   CSRF_COOKIE_SAMESITE=Lax
   SESSION_COOKIE_SAMESITE=Lax
   ```

4. **Restarts backend service**
   - Applies changes immediately

## Manual Fix (if script fails)

### Step 1: Edit settings.py

```bash
sudo nano /opt/ciso-assistant/ciso-assistant-community/backend/ciso_assistant/settings.py
```

Find the line:
```python
load_dotenv(BASE_DIR / ".meta")
```

Add after it:
```python
load_dotenv(BASE_DIR / ".env")  # Load environment variables
```

Add at the end of the file:
```python
# Cookie Security Settings (read from environment)
CSRF_COOKIE_SECURE = os.environ.get("CSRF_COOKIE_SECURE", "False") == "True"
SESSION_COOKIE_SECURE = os.environ.get("SESSION_COOKIE_SECURE", "False") == "True"
SECURE_SSL_REDIRECT = os.environ.get("SECURE_SSL_REDIRECT", "False") == "True"
CSRF_COOKIE_SAMESITE = os.environ.get("CSRF_COOKIE_SAMESITE", "Lax")
SESSION_COOKIE_SAMESITE = os.environ.get("SESSION_COOKIE_SAMESITE", "Lax")

logger.info("Cookie Security Settings:")
logger.info(f"  CSRF_COOKIE_SECURE: {CSRF_COOKIE_SECURE}")
logger.info(f"  SESSION_COOKIE_SECURE: {SESSION_COOKIE_SECURE}")
```

### Step 2: Edit .env

```bash
sudo nano /opt/ciso-assistant/ciso-assistant-community/backend/.env
```

Add these lines:
```
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False
SECURE_SSL_REDIRECT=False
CSRF_COOKIE_SAMESITE=Lax
SESSION_COOKIE_SAMESITE=Lax
```

### Step 3: Restart

```bash
sudo systemctl restart ciso-assistant-backend
sudo systemctl status ciso-assistant-backend
```

## Verification

1. **Check backend logs:**
```bash
sudo journalctl -u ciso-assistant-backend -n 50 | grep "Cookie Security"
```

Expected output:
```
Cookie Security Settings:
  CSRF_COOKIE_SECURE: False
  SESSION_COOKIE_SECURE: False
  SECURE_SSL_REDIRECT: False
```

2. **Test in browser:**
   - Open: http://13.251.15.11
   - Open browser DevTools (F12) → Console
   - Should NOT see cookie rejection errors
   - Login should work

3. **Check cookies:**
   - DevTools → Application → Cookies
   - Should see: `csrftoken`, `token`, `allauth_session_token`
   - "Secure" column should be empty (not ✓)

## For Production with HTTPS

When you set up HTTPS with SSL certificate:

1. Update .env:
```
CSRF_COOKIE_SECURE=True
SESSION_COOKIE_SECURE=True
SECURE_SSL_REDIRECT=True
```

2. Restart:
```bash
sudo systemctl restart ciso-assistant-backend
```

## Troubleshooting

### Still seeing cookie errors?

1. **Clear browser cache and cookies**
   - DevTools → Application → Clear storage

2. **Check if settings are loaded:**
```bash
sudo -u cisoapp /opt/ciso-assistant/venv/bin/python \
  /opt/ciso-assistant/ciso-assistant-community/backend/manage.py shell

# In Python shell:
from django.conf import settings
print(f"CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
print(f"SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")
# Should print: False, False
```

3. **Check .env is loaded:**
```bash
sudo journalctl -u ciso-assistant-backend -n 200 | grep -i "cookie\|csrf"
```

### Frontend still having issues?

Check frontend environment variables:
```bash
# Check frontend .env
cat /opt/ciso-assistant/ciso-assistant-community/frontend/.env

# Should have:
PUBLIC_BACKEND_API_URL=http://localhost:8000
# or
PUBLIC_BACKEND_API_URL=http://13.251.15.11:8000
```

## Security Note

⚠️ **These settings allow cookies over unencrypted HTTP connections.**

This is acceptable for:
- Development/testing environments
- Internal networks
- VPN-only access

For production with public internet access, you MUST:
1. Set up HTTPS with valid SSL certificate
2. Change settings back to `True`
3. Use secure communication

## Files Modified

- `/opt/ciso-assistant/ciso-assistant-community/backend/ciso_assistant/settings.py`
- `/opt/ciso-assistant/ciso-assistant-community/backend/.env`

Backups created with timestamp: `*.backup-YYYYMMDD-HHMMSS`
