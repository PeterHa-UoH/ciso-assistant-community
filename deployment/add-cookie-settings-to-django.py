#!/usr/bin/env python3
"""
Add Cookie Security Settings to Django settings.py
This ensures Django respects the .env security settings
"""

import os
import sys

SETTINGS_FILE = "/opt/ciso-assistant/ciso-assistant-community/backend/ciso_assistant/settings.py"

# Settings to add at the end of the file
COOKIE_SETTINGS = '''
# Cookie Security Settings (read from environment)
# These must be set to False for HTTP access (non-HTTPS)
CSRF_COOKIE_SECURE = os.environ.get("CSRF_COOKIE_SECURE", "False") == "True"
SESSION_COOKIE_SECURE = os.environ.get("SESSION_COOKIE_SECURE", "False") == "True"
SECURE_SSL_REDIRECT = os.environ.get("SECURE_SSL_REDIRECT", "False") == "True"
CSRF_COOKIE_SAMESITE = os.environ.get("CSRF_COOKIE_SAMESITE", "Lax")
SESSION_COOKIE_SAMESITE = os.environ.get("SESSION_COOKIE_SAMESITE", "Lax")

# Ensure cookies work over HTTP for development/testing
if not CSRF_COOKIE_SECURE:
    logger.info("CSRF cookies will be sent over HTTP (CSRF_COOKIE_SECURE=False)")
if not SESSION_COOKIE_SECURE:
    logger.info("Session cookies will be sent over HTTP (SESSION_COOKIE_SECURE=False)")
'''

def main():
    if not os.path.exists(SETTINGS_FILE):
        print(f"ERROR: Settings file not found: {SETTINGS_FILE}")
        sys.exit(1)
    
    # Read current settings
    with open(SETTINGS_FILE, 'r') as f:
        content = f.read()
    
    # Check if already added
    if 'CSRF_COOKIE_SECURE = os.environ.get' in content:
        print("✓ Cookie security settings already present in settings.py")
        return
    
    # Backup
    backup_file = f"{SETTINGS_FILE}.backup-cookies"
    with open(backup_file, 'w') as f:
        f.write(content)
    print(f"✓ Backup created: {backup_file}")
    
    # Add settings at the end
    with open(SETTINGS_FILE, 'a') as f:
        f.write('\n')
        f.write(COOKIE_SETTINGS)
    
    print("✓ Cookie security settings added to settings.py")
    print("\nAdded settings:")
    print("  - CSRF_COOKIE_SECURE (from env)")
    print("  - SESSION_COOKIE_SECURE (from env)")
    print("  - SECURE_SSL_REDIRECT (from env)")
    print("  - CSRF_COOKIE_SAMESITE")
    print("  - SESSION_COOKIE_SAMESITE")

if __name__ == "__main__":
    main()
