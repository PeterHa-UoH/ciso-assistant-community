# collectstatic Unknown Command Fix

## Error
```
Unknown command: 'collectstatic'
Type 'manage.py help' for usage.
[ERROR] Static files collection failed
```

## Root Cause

**CISO Assistant Architecture:**
- In **production mode** (`DEBUG=False`): Static files are served by the **frontend** (Vite/SvelteKit)
- `django.contrib.staticfiles` is **only added to INSTALLED_APPS when DEBUG=True**
- Without staticfiles app, the `collectstatic` command doesn't exist

**From settings.py (lines 304-306):**
```python
if DEBUG:
    INSTALLED_APPS.append("django.contrib.staticfiles")
    STATIC_URL = "/static/"
    STATIC_ROOT = BASE_DIR / "static"
```

**Deployment script was:**
- Setting `DEBUG=False` (production mode)
- Then trying to run `collectstatic` → **COMMAND DOESN'T EXIST**

## Fix Applied

Changed the collectstatic step to be conditional:

**Before:**
```bash
# Collect static files
log_info "Collecting static files..."
sudo -u ${APP_USER} ${VENV_DIR}/bin/python ${BACKEND_DIR}/manage.py collectstatic --noinput || error_exit "Static files collection failed"
```

**After:**
```bash
# Collect static files
# Note: CISO Assistant only includes staticfiles app in DEBUG mode
# In production (DEBUG=False), static files are served by the frontend
# So we skip collectstatic in production mode
if [[ "${DEBUG:-False}" == "True" ]]; then
    log_info "Collecting static files (DEBUG mode)..."
    sudo -u ${APP_USER} ${VENV_DIR}/bin/python ${BACKEND_DIR}/manage.py collectstatic --noinput || error_exit "Static files collection failed"
    log_info "Static files collected successfully"
else
    log_info "Skipping collectstatic (production mode - static files served by frontend)"
fi
```

## Why This Design?

CISO Assistant uses a **modern architecture**:
- **Backend (Django)**: API only, no templates, no static files in production
- **Frontend (SvelteKit)**: Serves all static assets, handles routing, SSR

This is different from traditional Django apps where backend serves everything.

## Verification

After deployment, you'll see:
```
[INFO] Skipping collectstatic (production mode - static files served by frontend)
[INFO] Running database migrations...
```

This is **correct behavior** for CISO Assistant production deployment.

## Files Modified

- `03-backend-deploy.sh` - Lines ~277-285: Made collectstatic conditional on DEBUG mode

## Deployment

Upload the updated script and re-run:
```bash
sudo ~/03-backend-deploy.sh
```

The deployment should now continue past this step successfully.
