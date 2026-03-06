#!/bin/bash
###############################################################################
# CSRF Cookie Diagnostic Tool - NO CHANGES MADE
# This script only reads and reports, it does not modify anything
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

TIMESTAMP=$(date +%Y%m%d-%H%M%S)
REPORT_FILE="/tmp/csrf-diagnostic-${TIMESTAMP}.log"

echo -e "${BLUE}==========================================${NC}" | tee -a "${REPORT_FILE}"
echo -e "${BLUE}CSRF Cookie Diagnostic Report${NC}" | tee -a "${REPORT_FILE}"
echo -e "${BLUE}Generated: $(date)${NC}" | tee -a "${REPORT_FILE}"
echo -e "${BLUE}==========================================${NC}" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

BACKEND_DIR="/opt/ciso-assistant/ciso-assistant-community/backend"
SETTINGS_FILE="${BACKEND_DIR}/ciso_assistant/settings.py"
ENV_FILE="${BACKEND_DIR}/.env"

#######################################
# Section 1: EC2 Network Info
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}1. EC2 NETWORK CONFIGURATION${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null || echo "N/A")
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname 2>/dev/null || echo "N/A")
PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null || echo "N/A")

echo "Public IP:  ${PUBLIC_IP}" | tee -a "${REPORT_FILE}"
echo "Public DNS: ${PUBLIC_DNS}" | tee -a "${REPORT_FILE}"
echo "Private IP: ${PRIVATE_IP}" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 2: File Existence Check
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}2. FILE EXISTENCE CHECK${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

if [[ -f "${SETTINGS_FILE}" ]]; then
    echo -e "${GREEN}✓${NC} settings.py exists: ${SETTINGS_FILE}" | tee -a "${REPORT_FILE}"
    ls -lh "${SETTINGS_FILE}" | tee -a "${REPORT_FILE}"
else
    echo -e "${RED}✗${NC} settings.py NOT FOUND: ${SETTINGS_FILE}" | tee -a "${REPORT_FILE}"
fi

if [[ -f "${ENV_FILE}" ]]; then
    echo -e "${GREEN}✓${NC} .env exists: ${ENV_FILE}" | tee -a "${REPORT_FILE}"
    ls -lh "${ENV_FILE}" | tee -a "${REPORT_FILE}"
else
    echo -e "${RED}✗${NC} .env NOT FOUND: ${ENV_FILE}" | tee -a "${REPORT_FILE}"
fi
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 3: .env File Analysis
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}3. .ENV FILE ANALYSIS${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

if [[ -f "${ENV_FILE}" ]]; then
    echo "Cookie-related settings in .env:" | tee -a "${REPORT_FILE}"
    
    CSRF_SECURE=$(grep "^CSRF_COOKIE_SECURE=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    SESSION_SECURE=$(grep "^SESSION_COOKIE_SECURE=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    SSL_REDIRECT=$(grep "^SECURE_SSL_REDIRECT=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    CSRF_SAMESITE=$(grep "^CSRF_COOKIE_SAMESITE=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    
    echo "  CSRF_COOKIE_SECURE: ${CSRF_SECURE}" | tee -a "${REPORT_FILE}"
    echo "  SESSION_COOKIE_SECURE: ${SESSION_SECURE}" | tee -a "${REPORT_FILE}"
    echo "  SECURE_SSL_REDIRECT: ${SSL_REDIRECT}" | tee -a "${REPORT_FILE}"
    echo "  CSRF_COOKIE_SAMESITE: ${CSRF_SAMESITE}" | tee -a "${REPORT_FILE}"
    echo "" | tee -a "${REPORT_FILE}"
    
    echo "URL settings in .env:" | tee -a "${REPORT_FILE}"
    CISO_URL=$(grep "^CISO_ASSISTANT_URL=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    ALLOWED_HOSTS=$(grep "^ALLOWED_HOSTS=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    CSRF_ORIGINS=$(grep "^CSRF_TRUSTED_ORIGINS=" "${ENV_FILE}" 2>/dev/null || echo "NOT FOUND")
    
    echo "  CISO_ASSISTANT_URL: ${CISO_URL}" | tee -a "${REPORT_FILE}"
    echo "  ALLOWED_HOSTS: ${ALLOWED_HOSTS}" | tee -a "${REPORT_FILE}"
    echo "  CSRF_TRUSTED_ORIGINS: ${CSRF_ORIGINS}" | tee -a "${REPORT_FILE}"
fi
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 4: settings.py Analysis
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}4. SETTINGS.PY ANALYSIS${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

if [[ -f "${SETTINGS_FILE}" ]]; then
    echo "Checking for .env loading:" | tee -a "${REPORT_FILE}"
    if grep -q 'load_dotenv(BASE_DIR / ".env")' "${SETTINGS_FILE}"; then
        echo -e "  ${GREEN}✓${NC} .env loading FOUND" | tee -a "${REPORT_FILE}"
        grep -n 'load_dotenv' "${SETTINGS_FILE}" | head -5 | tee -a "${REPORT_FILE}"
    else
        echo -e "  ${RED}✗${NC} .env loading NOT FOUND" | tee -a "${REPORT_FILE}"
    fi
    echo "" | tee -a "${REPORT_FILE}"
    
    echo "Checking for explicit cookie settings:" | tee -a "${REPORT_FILE}"
    if grep -q "CSRF_COOKIE_SECURE" "${SETTINGS_FILE}"; then
        echo -e "  ${GREEN}✓${NC} Cookie settings FOUND in settings.py" | tee -a "${REPORT_FILE}"
        echo "  Lines found:" | tee -a "${REPORT_FILE}"
        grep -n "CSRF_COOKIE_SECURE\|SESSION_COOKIE_SECURE\|CSRF_COOKIE_HTTPONLY\|ACCOUNT_DEFAULT_HTTP_PROTOCOL" "${SETTINGS_FILE}" | tee -a "${REPORT_FILE}"
    else
        echo -e "  ${RED}✗${NC} Cookie settings NOT FOUND in settings.py" | tee -a "${REPORT_FILE}"
    fi
    echo "" | tee -a "${REPORT_FILE}"
    
    echo "Checking for CSRF_TRUSTED_ORIGINS in settings.py:" | tee -a "${REPORT_FILE}"
    if grep -q "CSRF_TRUSTED_ORIGINS" "${SETTINGS_FILE}"; then
        echo -e "  ${GREEN}✓${NC} CSRF_TRUSTED_ORIGINS FOUND" | tee -a "${REPORT_FILE}"
        grep -n "CSRF_TRUSTED_ORIGINS" "${SETTINGS_FILE}" | tee -a "${REPORT_FILE}"
    else
        echo -e "  ${YELLOW}⚠${NC} CSRF_TRUSTED_ORIGINS NOT FOUND" | tee -a "${REPORT_FILE}"
    fi
fi
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 5: Django Runtime Settings
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}5. DJANGO RUNTIME SETTINGS${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

echo "Checking what Django is ACTUALLY using at runtime..." | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

DJANGO_SETTINGS=$(sudo -u cisoapp /opt/ciso-assistant/venv/bin/python << 'PYEOF' 2>&1
import os
import sys
sys.path.insert(0, '/opt/ciso-assistant/ciso-assistant-community/backend')
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'ciso_assistant.settings')

try:
    import django
    django.setup()
    from django.conf import settings
    
    print("Cookie Security Settings:")
    print(f"  CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
    print(f"  SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")
    print(f"  SECURE_SSL_REDIRECT: {getattr(settings, 'SECURE_SSL_REDIRECT', 'NOT SET')}")
    print(f"  CSRF_COOKIE_HTTPONLY: {settings.CSRF_COOKIE_HTTPONLY}")
    print(f"  CSRF_COOKIE_SAMESITE: {settings.CSRF_COOKIE_SAMESITE}")
    print(f"  SESSION_COOKIE_SAMESITE: {settings.SESSION_COOKIE_SAMESITE}")
    print()
    print("Django-allauth Settings:")
    print(f"  ACCOUNT_DEFAULT_HTTP_PROTOCOL: {getattr(settings, 'ACCOUNT_DEFAULT_HTTP_PROTOCOL', 'NOT SET')}")
    print()
    print("URL Settings:")
    print(f"  ALLOWED_HOSTS: {settings.ALLOWED_HOSTS}")
    print(f"  CSRF_TRUSTED_ORIGINS: {getattr(settings, 'CSRF_TRUSTED_ORIGINS', 'NOT SET')}")
    print()
    
    # Critical check
    if settings.CSRF_COOKIE_SECURE == True:
        print("❌ PROBLEM: CSRF_COOKIE_SECURE is True (should be False for HTTP)")
    else:
        print("✓ CSRF_COOKIE_SECURE is correctly False")
        
    if settings.SESSION_COOKIE_SECURE == True:
        print("❌ PROBLEM: SESSION_COOKIE_SECURE is True (should be False for HTTP)")
    else:
        print("✓ SESSION_COOKIE_SECURE is correctly False")
        
except Exception as e:
    print(f"ERROR loading Django settings: {e}")
    import traceback
    traceback.print_exc()
PYEOF
)

echo "$DJANGO_SETTINGS" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 6: Service Status
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}6. SERVICE STATUS${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

echo "Backend service status:" | tee -a "${REPORT_FILE}"
if systemctl is-active --quiet ciso-assistant-backend; then
    echo -e "${GREEN}✓${NC} ciso-assistant-backend is running" | tee -a "${REPORT_FILE}"
else
    echo -e "${RED}✗${NC} ciso-assistant-backend is NOT running" | tee -a "${REPORT_FILE}"
fi

systemctl status ciso-assistant-backend --no-pager -l | head -20 | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 7: Recent Backend Logs
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}7. RECENT BACKEND LOGS (Last 30 lines)${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

journalctl -u ciso-assistant-backend -n 30 --no-pager | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 8: API Testing
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}8. API ENDPOINT TESTING${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

echo "Testing CSRF endpoint (http://localhost:8000/api/csrf/):" | tee -a "${REPORT_FILE}"
CSRF_RESPONSE=$(curl -sS -v http://localhost:8000/api/csrf/ 2>&1)
echo "$CSRF_RESPONSE" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

# Check for Set-Cookie headers
echo "Analyzing Set-Cookie headers from response:" | tee -a "${REPORT_FILE}"
if echo "$CSRF_RESPONSE" | grep -i "Set-Cookie.*secure" >/dev/null; then
    echo -e "${RED}❌ FOUND 'Secure' flag in cookies - THIS IS THE PROBLEM${NC}" | tee -a "${REPORT_FILE}"
    echo "$CSRF_RESPONSE" | grep -i "Set-Cookie" | tee -a "${REPORT_FILE}"
else
    echo -e "${GREEN}✓ No 'Secure' flag found in cookies${NC}" | tee -a "${REPORT_FILE}"
fi
echo "" | tee -a "${REPORT_FILE}"

#######################################
# Section 9: Summary & Recommendations
#######################################
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}9. SUMMARY & DIAGNOSIS${NC}" | tee -a "${REPORT_FILE}"
echo -e "${CYAN}═══════════════════════════════════════${NC}" | tee -a "${REPORT_FILE}"

# Analyze findings
ISSUES_FOUND=0

if echo "$DJANGO_SETTINGS" | grep -q "CSRF_COOKIE_SECURE: True"; then
    echo -e "${RED}❌ Issue #1: Django runtime has CSRF_COOKIE_SECURE=True${NC}" | tee -a "${REPORT_FILE}"
    ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

if echo "$DJANGO_SETTINGS" | grep -q "SESSION_COOKIE_SECURE: True"; then
    echo -e "${RED}❌ Issue #2: Django runtime has SESSION_COOKIE_SECURE=True${NC}" | tee -a "${REPORT_FILE}"
    ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

if [[ "$CSRF_SECURE" == "NOT FOUND" ]]; then
    echo -e "${YELLOW}⚠ Issue #3: CSRF_COOKIE_SECURE not set in .env${NC}" | tee -a "${REPORT_FILE}"
    ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

if ! grep -q 'load_dotenv(BASE_DIR / ".env")' "${SETTINGS_FILE}" 2>/dev/null; then
    echo -e "${YELLOW}⚠ Issue #4: settings.py not loading .env file${NC}" | tee -a "${REPORT_FILE}"
    ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

if ! grep -q "CSRF_COOKIE_SECURE" "${SETTINGS_FILE}" 2>/dev/null; then
    echo -e "${YELLOW}⚠ Issue #5: No explicit cookie settings in settings.py${NC}" | tee -a "${REPORT_FILE}"
    ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

echo "" | tee -a "${REPORT_FILE}"
echo -e "${BLUE}Total issues found: ${ISSUES_FOUND}${NC}" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"

if [ $ISSUES_FOUND -gt 0 ]; then
    echo -e "${YELLOW}RECOMMENDATION:${NC}" | tee -a "${REPORT_FILE}"
    echo "Run FORCE-HTTP-COOKIES.sh to fix these issues" | tee -a "${REPORT_FILE}"
else
    echo -e "${GREEN}No issues found - configuration appears correct${NC}" | tee -a "${REPORT_FILE}"
    echo "If login still fails, the issue may be browser cache or frontend configuration" | tee -a "${REPORT_FILE}"
fi

#######################################
# Report Location
#######################################
echo "" | tee -a "${REPORT_FILE}"
echo -e "${GREEN}==========================================${NC}" | tee -a "${REPORT_FILE}"
echo -e "${GREEN}Diagnostic Complete!${NC}" | tee -a "${REPORT_FILE}"
echo -e "${GREEN}==========================================${NC}" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"
echo "Full report saved to: ${REPORT_FILE}" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"
echo "To view the full report:" | tee -a "${REPORT_FILE}"
echo "  cat ${REPORT_FILE}" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"
echo "To download the report:" | tee -a "${REPORT_FILE}"
echo "  scp ec2-user@${PUBLIC_IP}:${REPORT_FILE} ./" | tee -a "${REPORT_FILE}"
echo "" | tee -a "${REPORT_FILE}"
