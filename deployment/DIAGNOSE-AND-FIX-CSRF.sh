#!/bin/bash
###############################################################################
# Diagnose and Fix CSRF Cookie Issue
# This will check what's actually happening and fix it
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE}CSRF Cookie Diagnostic & Fix${NC}"
echo -e "${BLUE}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

BACKEND_DIR="/opt/ciso-assistant/ciso-assistant-community/backend"
SETTINGS_FILE="${BACKEND_DIR}/ciso_assistant/settings.py"
ENV_FILE="${BACKEND_DIR}/.env"

echo -e "${YELLOW}Step 1: Checking current configuration...${NC}"
echo ""

# Check if .env file exists and has the settings
echo "Checking .env file:"
if [[ -f "${ENV_FILE}" ]]; then
    echo -e "${GREEN}✓${NC} .env exists"
    
    if grep -q "CSRF_COOKIE_SECURE=False" "${ENV_FILE}"; then
        echo -e "${GREEN}✓${NC} CSRF_COOKIE_SECURE=False found in .env"
    else
        echo -e "${RED}✗${NC} CSRF_COOKIE_SECURE=False NOT found in .env"
    fi
    
    if grep -q "SESSION_COOKIE_SECURE=False" "${ENV_FILE}"; then
        echo -e "${GREEN}✓${NC} SESSION_COOKIE_SECURE=False found in .env"
    else
        echo -e "${RED}✗${NC} SESSION_COOKIE_SECURE=False NOT found in .env"
    fi
else
    echo -e "${RED}✗${NC} .env file not found!"
fi

echo ""
echo "Checking settings.py:"
if [[ -f "${SETTINGS_FILE}" ]]; then
    echo -e "${GREEN}✓${NC} settings.py exists"
    
    if grep -q 'load_dotenv(BASE_DIR / ".env")' "${SETTINGS_FILE}"; then
        echo -e "${GREEN}✓${NC} .env loading found in settings.py"
    else
        echo -e "${RED}✗${NC} .env loading NOT found in settings.py"
    fi
    
    if grep -q "CSRF_COOKIE_SECURE = os.environ.get" "${SETTINGS_FILE}"; then
        echo -e "${GREEN}✓${NC} CSRF_COOKIE_SECURE setting found in settings.py"
    else
        echo -e "${RED}✗${NC} CSRF_COOKIE_SECURE setting NOT found in settings.py"
    fi
else
    echo -e "${RED}✗${NC} settings.py not found!"
fi

echo ""
echo -e "${YELLOW}Step 2: Checking what Django is actually using...${NC}"
echo ""

# Check actual Django settings
DJANGO_CHECK=$(sudo -u cisoapp /opt/ciso-assistant/venv/bin/python << 'PYEOF'
import os
import sys
sys.path.insert(0, '/opt/ciso-assistant/ciso-assistant-community/backend')
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'ciso_assistant.settings')

import django
django.setup()

from django.conf import settings

print(f"CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
print(f"SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")
print(f"CSRF_COOKIE_SAMESITE: {getattr(settings, 'CSRF_COOKIE_SAMESITE', 'NOT SET')}")
print(f"SESSION_COOKIE_SAMESITE: {getattr(settings, 'SESSION_COOKIE_SAMESITE', 'NOT SET')}")
PYEOF
)

echo "$DJANGO_CHECK"
echo ""

# Check if the values are wrong
if echo "$DJANGO_CHECK" | grep -q "CSRF_COOKIE_SECURE: True"; then
    echo -e "${RED}⚠ PROBLEM FOUND: Django is using CSRF_COOKIE_SECURE=True${NC}"
    echo "This means the settings are not being read correctly!"
    NEEDS_FIX=true
else
    echo -e "${GREEN}✓${NC} Django is correctly using CSRF_COOKIE_SECURE=False"
    NEEDS_FIX=false
fi

if [[ "$NEEDS_FIX" == "true" ]]; then
    echo ""
    echo -e "${YELLOW}Step 3: Applying comprehensive fix...${NC}"
    echo ""
    
    # Backup
    TIMESTAMP=$(date +%Y%m%d-%H%M%S)
    cp "${SETTINGS_FILE}" "${SETTINGS_FILE}.backup-${TIMESTAMP}"
    cp "${ENV_FILE}" "${ENV_FILE}.backup-${TIMESTAMP}"
    echo -e "${GREEN}✓${NC} Backups created"
    
    # Fix 1: Ensure .env has correct settings at the TOP (so they're not overridden)
    echo "Fixing .env..."
    
    # Create a new .env with cookie settings at the top
    {
        echo "# Cookie Security Settings - MUST BE AT TOP - DO NOT MOVE"
        echo "CSRF_COOKIE_SECURE=False"
        echo "SESSION_COOKIE_SECURE=False"
        echo "SECURE_SSL_REDIRECT=False"
        echo "CSRF_COOKIE_SAMESITE=Lax"
        echo "SESSION_COOKIE_SAMESITE=Lax"
        echo ""
        # Add the rest of the file, removing any duplicate cookie settings
        grep -v "^CSRF_COOKIE_SECURE=" "${ENV_FILE}" | \
        grep -v "^SESSION_COOKIE_SECURE=" | \
        grep -v "^SECURE_SSL_REDIRECT=" | \
        grep -v "^CSRF_COOKIE_SAMESITE=" | \
        grep -v "^SESSION_COOKIE_SAMESITE="
    } > "${ENV_FILE}.tmp"
    mv "${ENV_FILE}.tmp" "${ENV_FILE}"
    
    echo -e "${GREEN}✓${NC} .env updated with cookie settings at top"
    
    # Fix 2: Ensure settings.py loads .env early
    echo "Fixing settings.py..."
    
    # Check if load_dotenv for .env exists
    if ! grep -q 'load_dotenv(BASE_DIR / ".env")' "${SETTINGS_FILE}"; then
        # Add it right after loading .meta
        sed -i '/load_dotenv(BASE_DIR \/ ".meta")/a load_dotenv(BASE_DIR / ".env")  # Load environment variables for deployment' "${SETTINGS_FILE}"
        echo -e "${GREEN}✓${NC} Added .env loading"
    else
        echo -e "${GREEN}✓${NC} .env loading already present"
    fi
    
    # Fix 3: Add explicit cookie settings AFTER all imports but BEFORE other settings
    if ! grep -q "# COOKIE SECURITY SETTINGS - DO NOT REMOVE" "${SETTINGS_FILE}"; then
        # Find line number after VERSION definition
        LINE_NUM=$(grep -n "^VERSION = " "${SETTINGS_FILE}" | head -1 | cut -d: -f1)
        if [[ -n "$LINE_NUM" ]]; then
            LINE_NUM=$((LINE_NUM + 1))
            
            # Insert cookie settings
            sed -i "${LINE_NUM}i\\
\\
# COOKIE SECURITY SETTINGS - DO NOT REMOVE\\
# These must be set early and explicitly for django-allauth\\
CSRF_COOKIE_SECURE = os.environ.get(\"CSRF_COOKIE_SECURE\", \"False\") == \"True\"\\
SESSION_COOKIE_SECURE = os.environ.get(\"SESSION_COOKIE_SECURE\", \"False\") == \"True\"\\
SECURE_SSL_REDIRECT = os.environ.get(\"SECURE_SSL_REDIRECT\", \"False\") == \"True\"\\
CSRF_COOKIE_SAMESITE = os.environ.get(\"CSRF_COOKIE_SAMESITE\", \"Lax\")\\
SESSION_COOKIE_SAMESITE = os.environ.get(\"SESSION_COOKIE_SAMESITE\", \"Lax\")\\
\\
# Force these settings for HTTP access\\
if not CSRF_COOKIE_SECURE:\\
    os.environ[\"CSRF_COOKIE_SECURE\"] = \"False\"\\
if not SESSION_COOKIE_SECURE:\\
    os.environ[\"SESSION_COOKIE_SECURE\"] = \"False\"\\
" "${SETTINGS_FILE}"
            
            echo -e "${GREEN}✓${NC} Added explicit cookie settings early in settings.py"
        fi
    else
        echo -e "${GREEN}✓${NC} Cookie settings already present"
    fi
    
    # Fix 4: Fix ownership
    chown cisoapp:cisoapp "${SETTINGS_FILE}"
    chown cisoapp:cisoapp "${ENV_FILE}"
    echo -e "${GREEN}✓${NC} Ownership fixed"
    
    # Fix 5: Restart backend
    echo ""
    echo "Restarting backend..."
    systemctl restart ciso-assistant-backend
    sleep 5
    
    if systemctl is-active --quiet ciso-assistant-backend; then
        echo -e "${GREEN}✓${NC} Backend restarted"
    else
        echo -e "${RED}✗${NC} Backend failed to start!"
        journalctl -u ciso-assistant-backend -n 30 --no-pager
        exit 1
    fi
    
    # Verify fix
    echo ""
    echo -e "${YELLOW}Verifying fix...${NC}"
    
    VERIFY_CHECK=$(sudo -u cisoapp /opt/ciso-assistant/venv/bin/python << 'PYEOF'
import os
import sys
sys.path.insert(0, '/opt/ciso-assistant/ciso-assistant-community/backend')
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'ciso_assistant.settings')

import django
django.setup()

from django.conf import settings

print(f"CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
print(f"SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")

if settings.CSRF_COOKIE_SECURE == False and settings.SESSION_COOKIE_SECURE == False:
    print("STATUS: FIXED")
else:
    print("STATUS: STILL BROKEN")
PYEOF
)
    
    echo "$VERIFY_CHECK"
    
    if echo "$VERIFY_CHECK" | grep -q "STATUS: FIXED"; then
        echo ""
        echo -e "${GREEN}==========================================${NC}"
        echo -e "${GREEN}✅ FIX APPLIED SUCCESSFULLY!${NC}"
        echo -e "${GREEN}==========================================${NC}"
        echo ""
        echo "Next steps:"
        echo "1. Clear browser cache/cookies completely"
        echo "2. Try logging in again"
        echo "3. Correct password is: ChangeMe123! (capital M and E)"
        echo ""
    else
        echo ""
        echo -e "${RED}Fix did not work. Manual intervention needed.${NC}"
        echo "Check the logs: journalctl -u ciso-assistant-backend -n 50"
    fi
else
    echo ""
    echo -e "${GREEN}✅ Configuration is already correct!${NC}"
    echo ""
    echo "The issue might be:"
    echo "1. Browser cache - clear cookies completely"
    echo "2. Password typo - use: ChangeMe123! (capital M and E)"
    echo "3. Try incognito/private browsing mode"
fi

echo ""
echo -e "${BLUE}Done!${NC}"
