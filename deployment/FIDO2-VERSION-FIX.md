# fido2 Version Compatibility Fix

## Error
```
AttributeError: module 'fido2.features' has no attribute 'webauthn_json_mapping'
```

Occurs in:
```python
/opt/ciso-assistant/venv/lib64/python3.12/site-packages/allauth/mfa/webauthn/internal/auth.py", line 26
fido2.features.webauthn_json_mapping.enabled = True
```

## Root Cause

**Version Incompatibility:**
- Script was installing `fido2` **without version constraint** → pip installed latest version (2.0.0)
- **fido2 2.0.0** (released May 20, 2025) removed `webauthn_json_mapping` attribute
- **django-allauth 65.0.2** is **NOT compatible** with fido2 2.0.0
- Requires **fido2 1.x** (specifically >= 1.1.3, < 2.0.0)

**Breaking Change Timeline:**
- **May 20, 2025**: fido2 2.0.0 released - removed `webauthn_json_mapping` (now default behavior)
- **May 21, 2025**: django-allauth 65.8.1 released - added fido2 2.0.0 support
- **Our version**: django-allauth 65.0.2 (before the fix)

## Fix Applied

Changed installation from:
```bash
fido2 \  # Installs latest (2.0.0) - BREAKS!
```

To:
```bash
"fido2>=1.1.3,<2.0.0" \  # Installs 1.2.0 - WORKS!
```

This matches the pyproject.toml specification: `fido2 = "^1.1.3"`

## Why This Happened

The original manual dependency list had:
```bash
fido2 \  # No version constraint!
```

Without a version constraint, pip installs the **latest** version, which is fido2 2.0.0, causing the breaking change.

## Verification

After fix, check installed version:
```bash
/opt/ciso-assistant/venv/bin/pip show fido2
```

Expected output:
```
Name: fido2
Version: 1.2.0  # Or any 1.x version
```

## Alternative Solution (if needed)

If you want fido2 2.0.0 compatibility, upgrade django-allauth:
```bash
pip install "django-allauth[socialaccount,saml,mfa]>=65.8.1"
```

But this would require testing with CISO Assistant to ensure compatibility.

## Files Modified

- `03-backend-deploy.sh` - Line ~196: Changed `fido2 \` to `"fido2>=1.1.3,<2.0.0" \`

## Deployment

Upload the updated script and re-run:
```bash
sudo ~/03-backend-deploy.sh
```

Django should now start successfully with compatible fido2 version.
