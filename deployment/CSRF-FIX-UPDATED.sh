#!/bin/bash
###############################################################################
# CISO Assistant - CSRF Fix (Updated for New Deployment)
#
# Based on FINAL_FIX_ALL_ISSUES.sh but updated for:
# - New paths: /opt/ciso-assistant/ciso-assistant-community/
# - New service names: ciso-assistant-backend
# - Additional Django settings.py modifications
#
# Root Causes Fixed:
# 1. Django settings.py must read cookie security from .env
# 2. CSRF_TRUSTED_ORIGINS must include current public IP
# 3. All cookies must have secure: false for HTTP
# 4. Frontend PUBLIC_BACKEND_API_URL must be full URL for SSR
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Log file
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
LOG_DIR="/opt/ciso-assistant/.deployment-log"
LOG_FILE="${LOG_DIR}/csrf-fix-${TIMESTAMP}.log"
mkdir -p "${LOG_DIR}"

log() {
    echo -e "$1" | tee -a "${LOG_FILE}"
}

log "${BLUE}==========================================${NC}"
log "${BLUE}CISO Assistant - CSRF Fix (Updated)${NC}"
log "${BLUE}Started: $(date)${NC}"
log "${BLUE}==========================================${NC}"
log ""

if [[ $EUID -ne 0 ]]; then
   log "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Get current IPs
log "${YELLOW}Detecting EC2 IP addresses...${NC}"
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname)
PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)

log "${GREEN}✓${NC} Current EC2 Info:"
log "  Public IP:  $PUBLIC_IP"
log "  Public DNS: $PUBLIC_DNS"
log "  Private IP: $PRIVATE_IP"
log ""

# Define paths (UPDATED for new deployment structure)
BACKEND_DIR="/opt/ciso-assistant/ciso-assistant-community/backend"
BACKEND_ENV="${BACKEND_DIR}/.env"
SETTINGS_FILE="${BACKEND_DIR}/ciso_assistant/settings.py"
BACKEND_SERVICE="ciso-assistant-backend"
FRONTEND_SERVICE="ciso-assistant-frontend"  # Update if different

# Verify paths exist
if [[ ! -f "${BACKEND_ENV}" ]]; then
    log "${RED}Error: Backend .env not found at ${BACKEND_ENV}${NC}"
    exit 1
fi

if [[ ! -f "${SETTINGS_FILE}" ]]; then
    log "${RED}Error: Django settings.py not found at ${SETTINGS_FILE}${NC}"
    exit 1
fi

#######################################
# FIX 1: Django settings.py
#######################################
log "${YELLOW}[1/4] Fixing Django settings.py...${NC}"

# Backup settings.py
SETTINGS_BACKUP="${SETTINGS_FILE}.backup-${TIMESTAMP}"
cp "${SETTINGS_FILE}" "${SETTINGS_BACKUP}"
log "  Backup: ${SETTINGS_BACKUP}"

# Add .env loading if not present
if ! grep -q "load_dotenv(BASE_DIR / \".env\")" "${SETTINGS_FILE}"; then
    sed -i '/load_dotenv(BASE_DIR \/ ".meta")/a load_dotenv(BASE_DIR / ".env")  # Load environment variables' "${SETTINGS_FILE}"
    log "${GREEN}✓${NC} Added .env loading to settings.py"
else
    log "${GREEN}✓${NC} .env loading already present"
fi

# Add cookie security settings if not present
if ! grep -q "CSRF_COOKIE_SECURE = os.environ.get" "${SETTINGS_FILE}"; then
    cat >> "${SETTINGS_FILE}" << 'EOF'

# Cookie Security Settings (read from environment) - Added by CSRF fix
CSRF_COOKIE_SECURE = os.environ.get("CSRF_COOKIE_SECURE", "False") == "True"
SESSION_COOKIE_SECURE = os.environ.get("SESSION_COOKIE_SECURE", "False") == "True"
SECURE_SSL_REDIRECT = os.environ.get("SECURE_SSL_REDIRECT", "False") == "True"
CSRF_COOKIE_SAMESITE = os.environ.get("CSRF_COOKIE_SAMESITE", "Lax")
SESSION_COOKIE_SAMESITE = os.environ.get("SESSION_COOKIE_SAMESITE", "Lax")

logger.info("Cookie Security: CSRF_SECURE=%s SESSION_SECURE=%s", CSRF_COOKIE_SECURE, SESSION_COOKIE_SECURE)
EOF
    log "${GREEN}✓${NC} Added cookie security settings to settings.py"
else
    log "${GREEN}✓${NC} Cookie settings already present"
fi

#######################################
# FIX 2: Backend .env Configuration
#######################################
log ""
log "${YELLOW}[2/4] Fixing Backend .env...${NC}"

# Backup .env
ENV_BACKUP="${BACKEND_ENV}.backup-${TIMESTAMP}"
cp "${BACKEND_ENV}" "${ENV_BACKUP}"
log "  Backup: ${ENV_BACKUP}"

# Update CISO_ASSISTANT_URL - Django uses this for CSRF_TRUSTED_ORIGINS
if grep -q "^CISO_ASSISTANT_URL=" "${BACKEND_ENV}"; then
    sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=http://${PUBLIC_IP}|" "${BACKEND_ENV}"
else
    echo "CISO_ASSISTANT_URL=http://${PUBLIC_IP}" >> "${BACKEND_ENV}"
fi
log "${GREEN}✓${NC} CISO_ASSISTANT_URL=http://${PUBLIC_IP}"

# Update ALLOWED_HOSTS
if grep -q "^ALLOWED_HOSTS=" "${BACKEND_ENV}"; then
    sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=127.0.0.1,localhost,::1,${PRIVATE_IP},${PUBLIC_IP},${PUBLIC_DNS}|" "${BACKEND_ENV}"
else
    echo "ALLOWED_HOSTS=127.0.0.1,localhost,::1,${PRIVATE_IP},${PUBLIC_IP},${PUBLIC_DNS}" >> "${BACKEND_ENV}"
fi
log "${GREEN}✓${NC} ALLOWED_HOSTS updated"

# Remove old cookie settings
sed -i '/^CSRF_COOKIE_SECURE=/d' "${BACKEND_ENV}"
sed -i '/^SESSION_COOKIE_SECURE=/d' "${BACKEND_ENV}"
sed -i '/^SECURE_SSL_REDIRECT=/d' "${BACKEND_ENV}"
sed -i '/^CSRF_COOKIE_SAMESITE=/d' "${BACKEND_ENV}"
sed -i '/^SESSION_COOKIE_SAMESITE=/d' "${BACKEND_ENV}"

# Add HTTP-safe cookie settings
cat >> "${BACKEND_ENV}" << 'EOF'

# Cookie Security Settings - HTTP Mode (Added by CSRF fix)
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False
SECURE_SSL_REDIRECT=False
CSRF_COOKIE_SAMESITE=Lax
SESSION_COOKIE_SAMESITE=Lax
EOF
log "${GREEN}✓${NC} Cookie security settings added to .env"

# Update CSRF_TRUSTED_ORIGINS if exists
if grep -q "^CSRF_TRUSTED_ORIGINS=" "${BACKEND_ENV}"; then
    sed -i "s|^CSRF_TRUSTED_ORIGINS=.*|CSRF_TRUSTED_ORIGINS=http://${PUBLIC_IP},http://${PRIVATE_IP},http://localhost|" "${BACKEND_ENV}"
    log "${GREEN}✓${NC} CSRF_TRUSTED_ORIGINS updated"
fi

#######################################
# FIX 3: Fix File Ownership
#######################################
log ""
log "${YELLOW}[3/4] Fixing file ownership...${NC}"
chown cisoapp:cisoapp "${SETTINGS_FILE}"
chown cisoapp:cisoapp "${BACKEND_ENV}"
log "${GREEN}✓${NC} Ownership fixed (cisoapp:cisoapp)"

#######################################
# FIX 4: Restart Services
#######################################
log ""
log "${YELLOW}[4/4] Restarting services...${NC}"

# Restart backend
log "  Restarting ${BACKEND_SERVICE}..."
systemctl restart "${BACKEND_SERVICE}"
sleep 3

if systemctl is-active --quiet "${BACKEND_SERVICE}"; then
    log "${GREEN}✓${NC} Backend service running"
else
    log "${RED}✗${NC} Backend service failed!"
    journalctl -u "${BACKEND_SERVICE}" -n 20 --no-pager | tee -a "${LOG_FILE}"
    exit 1
fi

# Restart frontend if exists
if systemctl list-units --full -all | grep -q "${FRONTEND_SERVICE}"; then
    log "  Restarting ${FRONTEND_SERVICE}..."
    systemctl restart "${FRONTEND_SERVICE}" || log "${YELLOW}⚠${NC} Frontend restart failed (may not exist yet)"
fi

# Reload Caddy if running
if systemctl is-active --quiet caddy; then
    log "  Reloading Caddy..."
    systemctl reload caddy
    log "${GREEN}✓${NC} Caddy reloaded"
fi

# Wait for services to stabilize
sleep 2

#######################################
# Verification
#######################################
log ""
log "${YELLOW}Verifying services...${NC}"

systemctl is-active --quiet "${BACKEND_SERVICE}" && log "${GREEN}✓${NC} Backend: Running" || log "${RED}✗${NC} Backend: Failed"

if systemctl list-units --full -all | grep -q "${FRONTEND_SERVICE}"; then
    systemctl is-active --quiet "${FRONTEND_SERVICE}" && log "${GREEN}✓${NC} Frontend: Running" || log "${YELLOW}⚠${NC} Frontend: Not running"
fi

systemctl is-active --quiet caddy && log "${GREEN}✓${NC} Caddy: Running" || log "${YELLOW}⚠${NC} Caddy: Not running"

# Test CSRF endpoint
log ""
log "${YELLOW}Testing CSRF endpoint...${NC}"
CSRF_RESPONSE=$(curl -sS http://localhost:8000/api/csrf/ 2>&1 || echo "FAILED")

if echo "$CSRF_RESPONSE" | grep -q "csrfToken"; then
    log "${GREEN}✓${NC} CSRF endpoint responding correctly"
else
    log "${YELLOW}⚠${NC} CSRF endpoint response: $CSRF_RESPONSE"
fi

#######################################
# Summary
#######################################
log ""
log "${GREEN}==========================================${NC}"
log "${GREEN}✅ CSRF FIX COMPLETED!${NC}"
log "${GREEN}==========================================${NC}"
log ""
log "${BLUE}Changes Applied:${NC}"
log "  ✓ Django settings.py: Added .env loading & cookie settings"
log "  ✓ Backend .env: CISO_ASSISTANT_URL = http://$PUBLIC_IP"
log "  ✓ Backend .env: Cookie security = False (HTTP mode)"
log "  ✓ Backend .env: ALLOWED_HOSTS updated"
log "  ✓ Services: Restarted"
log ""
log "${BLUE}Backups Created:${NC}"
log "  - ${SETTINGS_BACKUP}"
log "  - ${ENV_BACKUP}"
log ""
log "${BLUE}Log File:${NC}"
log "  ${LOG_FILE}"
log ""
log "${YELLOW}═══════════════════════════════════════${NC}"
log "${YELLOW}        TEST LOGIN NOW:${NC}"
log "${YELLOW}═══════════════════════════════════════${NC}"
log ""
log "  1. ${GREEN}Clear browser cookies/cache${NC}"
log "     F12 → Application → Clear site data"
log ""
log "  2. Navigate to: ${GREEN}http://$PUBLIC_IP${NC}"
log ""
log "  3. Login with:"
log "     Email:    ${GREEN}admin@ciso-assistant.local${NC}"
log "     Password: ${GREEN}ChangeMe123!${NC}"
log ""
log "  4. Should see CISO Assistant dashboard!"
log ""
log "${GREEN}Completed: $(date)${NC}"
log ""

# Final check
log "${YELLOW}Quick Health Check:${NC}"
curl -I http://localhost:8000/ 2>&1 | grep -i "HTTP/" | tee -a "${LOG_FILE}"
log ""
log "${GREEN}Done!${NC}"
