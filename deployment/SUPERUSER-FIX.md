# Superuser Creation Fix - User Model Field Error

## Error
```
django.core.exceptions.FieldError: Cannot resolve keyword 'username' into field. 
Choices are: [..., email, ...]
```

Occurred at line 323 during superuser creation.

## Root Cause

**CISO Assistant Custom User Model:**
- Uses **email** as `USERNAME_FIELD`, not username
- From `iam/models.py`:
  ```python
  class User(AbstractBaseUser, AbstractBaseModel, FolderMixin):
      email = models.CharField(max_length=100, unique=True)
      USERNAME_FIELD = "email"  # <-- Uses email, not username!
      REQUIRED_FIELDS = []
  ```

**Deployment script was:**
```python
if not User.objects.filter(username='admin').exists():  # WRONG - no username field!
    User.objects.create_superuser(
        username='admin',  # WRONG
        email='admin@ciso-assistant.local',
        password='ChangeMe123!'
    )
```

## Fix Applied

Changed to use email-based authentication:

```python
from django.contrib.auth import get_user_model
User = get_user_model()
email = 'admin@ciso-assistant.local'
if not User.objects.filter(email=email).exists():  # Use email field
    user = User.objects.create_superuser(
        email=email,                    # Primary identifier
        password='ChangeMe123!',
        first_name='Admin',             # Optional fields
        last_name='User'
    )
    print(f"Superuser created successfully: {email}")
else:
    print(f"Superuser already exists: {email}")
```

## Why This Design?

CISO Assistant uses **email-based authentication** instead of username-based:
- More user-friendly (users remember emails better)
- Better for enterprise SSO integration
- Aligns with modern authentication practices
- Common in Django apps with django-allauth

## User Model Fields

The CISO Assistant User model has:
- ✅ `email` - unique identifier (USERNAME_FIELD)
- ✅ `first_name` - optional
- ✅ `last_name` - optional
- ✅ `password` - hashed password
- ✅ `is_superuser` - admin flag
- ✅ `is_active` - account active status
- ❌ `username` - **DOES NOT EXIST**

## Login Credentials

After fix, login with:
- **Email:** admin@ciso-assistant.local
- **Password:** ChangeMe123!
- **Important:** Change password immediately after first login!

## Files Modified

- `03-backend-deploy.sh` - Lines 321-336: Fixed superuser creation to use email

## Deployment

Upload the updated script and re-run:
```bash
sudo ~/03-backend-deploy.sh
```

Expected output:
```
[INFO] Creating Django superuser...
Superuser created successfully: admin@ciso-assistant.local
[INFO] Superuser setup completed
```

## Verification

After deployment, test login:
```bash
# Test authentication via Django shell
/opt/ciso-assistant/venv/bin/python /opt/ciso-assistant/ciso-assistant-community/backend/manage.py shell

# In Python shell:
from django.contrib.auth import get_user_model
User = get_user_model()
user = User.objects.get(email='admin@ciso-assistant.local')
print(f"User: {user.email}")
print(f"Is superuser: {user.is_superuser}")
print(f"Is active: {user.is_active}")
# Expected: User exists, is_superuser=True, is_active=True
```

## Related Django Settings

From `ciso_assistant/settings.py`:
```python
AUTH_USER_MODEL = "iam.User"  # Custom user model
```

This confirms CISO Assistant uses a completely custom User model, not Django's default.
