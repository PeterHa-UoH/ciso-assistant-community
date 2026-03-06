#!/bin/bash
###############################################################################
# Force HTTP Cookies Fix - Based on Working FINAL_FIX_ALL_ISSUES.sh
#
# The issue: Django-allauth ignores environment settings and forces secure cookies
# The fix: Override at Django level with explicit False values
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE}Force HTTP Cookies Fix${NC}"
echo -e "${BLUE}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Get IPs
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)

echo -e "${GREEN}Public IP: $PUBLIC_IP${NC}"
echo -e "${GREEN}Private IP: $PRIVATE_IP${NC}"
echo ""

BACKEND_DIR="/opt/ciso-assistant/ciso-assistant-community/backend"
SETTINGS_FILE="${BACKEND_DIR}/ciso_assistant/settings.py"
ENV_FILE="${BACKEND_DIR}/.env"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

#######################################
# Step 1: Fix settings.py to FORCE False values
#######################################
echo -e "${YELLOW}[1/3] Forcing cookie settings in Django...${NC}"

cp "${SETTINGS_FILE}" "${SETTINGS_FILE}.backup-${TIMESTAMP}"
echo "  Backup: ${SETTINGS_FILE}.backup-${TIMESTAMP}"

# Remove any existing cookie settings
sed -i '/^CSRF_COOKIE_SECURE/d' "${SETTINGS_FILE}"
sed -i '/^SESSION_COOKIE_SECURE/d' "${SETTINGS_FILE}"
sed -i '/^SECURE_SSL_REDIRECT/d' "${SETTINGS_FILE}"
sed -i '/^CSRF_COOKIE_SAMESITE/d' "${SETTINGS_FILE}"
sed -i '/^SESSION_COOKIE_SAMESITE/d' "${SETTINGS_FILE}"
sed -i '/# COOKIE SECURITY SETTINGS/,+15d' "${SETTINGS_FILE}"

# Add settings at the END of file (after all other settings so it overrides everything)
cat >> "${SETTINGS_FILE}" << 'EOF'

# ============================================================================
# FORCE HTTP COOKIE SETTINGS - ADDED BY FORCE-HTTP-COOKIES.sh
# These MUST be False for HTTP access. Do not change unless using HTTPS.
# ============================================================================

# Explicitly set to False - do not read from environment
CSRF_COOKIE_SECURE = False
SESSION_COOKIE_SECURE = False
SECURE_SSL_REDIRECT = False
CSRF_COOKIE_SAMESITE = 'Lax'
SESSION_COOKIE_SAMESITE = 'Lax'
CSRF_COOKIE_HTTPONLY = False  # Must be False so JavaScript can read it

# Django-allauth specific settings for HTTP
ACCOUNT_DEFAULT_HTTP_PROTOCOL = 'http'
ACCOUNT_EMAIL_VERIFICATION = 'none'  # Disable email verification for testing

# Session settings
SESSION_COOKIE_AGE = 86400  # 24 hours
SESSION_SAVE_EVERY_REQUEST = False

# Log these settings
import logging
logger = logging.getLogger(__name__)
logger.info(f"Cookie Settings: CSRF_SECURE={CSRF_COOKIE_SECURE}, SESSION_SECURE={SESSION_COOKIE_SECURE}")

EOF

echo -e "${GREEN}✓${NC} Cookie settings forced to False in settings.py"

#######################################
# Step 2: Update .env with correct URLs
#######################################
echo ""
echo -e "${YELLOW}[2/3] Updating backend .env...${NC}"

cp "${ENV_FILE}" "${ENV_FILE}.backup-${TIMESTAMP}"
echo "  Backup: ${ENV_FILE}.backup-${TIMESTAMP}"

# Update CISO_ASSISTANT_URL - this is critical for CSRF_TRUSTED_ORIGINS
sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=http://${PUBLIC_IP}|" "${ENV_FILE}"
sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=localhost,127.0.0.1,${PUBLIC_IP},${PRIVATE_IP}|" "${ENV_FILE}"

# Remove old cookie settings from .env (we're setting them in settings.py instead)
sed -i '/^CSRF_COOKIE_SECURE=/d' "${ENV_FILE}"
sed -i '/^SESSION_COOKIE_SECURE=/d' "${ENV_FILE}"
sed -i '/^SECURE_SSL_REDIRECT=/d' "${ENV_FILE}"

echo -e "${GREEN}✓${NC} Backend .env updated"
echo "  CISO_ASSISTANT_URL=http://${PUBLIC_IP}"
echo "  ALLOWED_HOSTS=localhost,127.0.0.1,${PUBLIC_IP},${PRIVATE_IP}"

# Fix ownership
chown cisoapp:cisoapp "${SETTINGS_FILE}"
chown cisoapp:cisoapp "${ENV_FILE}"

#######################################
# Step 3: Restart and verify
#######################################
echo ""
echo -e "${YELLOW}[3/3] Restarting backend...${NC}"

systemctl restart ciso-assistant-backend
sleep 5

if systemctl is-active --quiet ciso-assistant-backend; then
    echo -e "${GREEN}✓${NC} Backend restarted"
else
    echo -e "${RED}✗${NC} Backend failed to start!"
    journalctl -u ciso-assistant-backend -n 30 --no-pager
    exit 1
fi

# Verify settings
echo ""
echo -e "${YELLOW}Verifying Django settings...${NC}"

VERIFY=$(sudo -u cisoapp /opt/ciso-assistant/venv/bin/python << 'PYEOF'
import os
import sys
sys.path.insert(0, '/opt/ciso-assistant/ciso-assistant-community/backend')
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'ciso_assistant.settings')

import django
django.setup()

from django.conf import settings

print(f"CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
print(f"SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")
print(f"CSRF_COOKIE_HTTPONLY: {settings.CSRF_COOKIE_HTTPONLY}")
print(f"ACCOUNT_DEFAULT_HTTP_PROTOCOL: {getattr(settings, 'ACCOUNT_DEFAULT_HTTP_PROTOCOL', 'NOT SET')}")

if settings.CSRF_COOKIE_SECURE == False and settings.SESSION_COOKIE_SECURE == False:
    print("\n✓ COOKIES CORRECTLY SET TO FALSE")
    sys.exit(0)
else:
    print("\n✗ COOKIES STILL SECURE")
    sys.exit(1)
PYEOF
)

echo "$VERIFY"

if echo "$VERIFY" | grep -q "COOKIES CORRECTLY SET TO FALSE"; then
    echo ""
    echo -e "${GREEN}==========================================${NC}"
    echo -e "${GREEN}✅ FIX APPLIED SUCCESSFULLY!${NC}"
    echo -e "${GREEN}==========================================${NC}"
    echo ""
    echo -e "${YELLOW}IMPORTANT: Clear browser completely before testing${NC}"
    echo "  1. Press Ctrl+Shift+Delete"
    echo "  2. Select 'All time'"
    echo "  3. Check 'Cookies' and 'Cached images'"
    echo "  4. Click 'Clear data'"
    echo ""
    echo "Then test login at: ${GREEN}http://${PUBLIC_IP}${NC}"
    echo "  Email: admin@ciso-assistant.local"
    echo "  Password: ChangeMe123!"
    echo ""
else
    echo ""
    echo -e "${RED}Fix verification failed - manual check needed${NC}"
    echo "Check logs: journalctl -u ciso-assistant-backend -n 50"
fi

# Test CSRF endpoint
echo ""
echo -e "${YELLOW}Testing CSRF endpoint...${NC}"
CSRF_TEST=$(curl -sS http://localhost:8000/api/csrf/ 2>&1)
if echo "$CSRF_TEST" | grep -q "csrfToken"; then
    echo -e "${GREEN}✓${NC} CSRF endpoint responding"
else
    echo -e "${YELLOW}⚠${NC} CSRF response: $CSRF_TEST"
fi

echo ""
echo -e "${BLUE}Done!${NC}"
