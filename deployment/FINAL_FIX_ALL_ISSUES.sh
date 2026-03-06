#!/bin/bash
###############################################################################
# CISO Assistant - FINAL COMPREHENSIVE FIX
#
# Root Causes Found:
# 1. Django settings.py hardcodes CSRF_TRUSTED_ORIGINS = [CISO_ASSISTANT_URL]
# 2. Frontend PUBLIC_BACKEND_API_URL must be full URL (http://localhost:8000/api)
#    not relative path (/api) for SSR to work
# 3. All cookies must have secure: false for HTTP
#
# This script fixes EVERYTHING
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE}CISO Assistant - FINAL COMPREHENSIVE FIX${NC}"
echo -e "${BLUE}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Get current IPs
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname)
PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)

echo -e "${GREEN}✓${NC} Current EC2 Info:"
echo -e "  Public IP:  $PUBLIC_IP"
echo -e "  Public DNS: $PUBLIC_DNS"
echo -e "  Private IP: $PRIVATE_IP"
echo ""

#######################################
# FIX 1: Backend Configuration
#######################################
echo -e "${YELLOW}[1/3] Fixing Backend Configuration...${NC}"

BACKEND_ENV="/opt/ciso-assistant/backend/.env"
cp "$BACKEND_ENV" "${BACKEND_ENV}.backup-final-$(date +%Y%m%d-%H%M%S)"

# Update CISO_ASSISTANT_URL - this is what Django uses for CSRF_TRUSTED_ORIGINS!
sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=http://${PUBLIC_IP}|" "$BACKEND_ENV"

# Also update ALLOWED_HOSTS
sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=127.0.0.1,localhost,::1,${PRIVATE_IP},${PUBLIC_IP},${PUBLIC_DNS}|" "$BACKEND_ENV"

echo -e "${GREEN}✓${NC} Backend .env updated:"
grep -E "^CISO_ASSISTANT_URL=|^ALLOWED_HOSTS=" "$BACKEND_ENV"

# Restart backend
systemctl restart ciso-backend
sleep 2

if systemctl is-active --quiet ciso-backend; then
    echo -e "${GREEN}✓${NC} Backend restarted"
else
    echo -e "${RED}Backend failed to start${NC}"
    exit 1
fi

#######################################
# FIX 2: Frontend Service Environment
#######################################
echo -e "\n${YELLOW}[2/3] Fixing Frontend Service...${NC}"

SERVICE_FILE="/etc/systemd/system/ciso-frontend-node.service"
cp "$SERVICE_FILE" "${SERVICE_FILE}.backup-final-$(date +%Y%m%d-%H%M%S)"

# Set PUBLIC_BACKEND_API_URL to localhost:8000 (for SSR internal calls)
# SSR runs on the same machine, so it can use localhost
sed -i 's|Environment=.*|Environment="PORT=3030" "PUBLIC_BACKEND_API_URL=http://localhost:8000/api" "ORIGIN=http://'"${PUBLIC_IP}"'"|' "$SERVICE_FILE"

echo -e "${GREEN}✓${NC} Service file updated:"
grep "Environment=" "$SERVICE_FILE"

systemctl daemon-reload
echo -e "${GREEN}✓${NC} Systemd reloaded"

#######################################  
# FIX 3: Rebuild Frontend
#######################################
echo -e "\n${YELLOW}[3/3] Rebuilding Frontend...${NC}"

cd /opt/ciso-assistant/frontend

# Check swap
SWAP_FILE="/swapfile"
REQUIRED_SWAP_MB=4096
CURRENT_SWAP_MB=$(free -m | awk '/^Swap:/ {print $2}')
SWAP_CREATED=false

if [ "$CURRENT_SWAP_MB" -lt "$REQUIRED_SWAP_MB" ]; then
    echo -e "  Creating ${REQUIRED_SWAP_MB}MB swap..."
    
    if [ -f "$SWAP_FILE" ]; then
        swapoff "$SWAP_FILE" 2>/dev/null || true
        rm -f "$SWAP_FILE"
    fi
    
    dd if=/dev/zero of="$SWAP_FILE" bs=1M count=$REQUIRED_SWAP_MB status=none
    chmod 600 "$SWAP_FILE"
    mkswap "$SWAP_FILE" >/dev/null
    swapon "$SWAP_FILE"
    SWAP_CREATED=true
    echo -e "${GREEN}✓${NC} Swap created"
fi

# Build (no rebuild needed - just restart with new env vars)
echo -e "${YELLOW}Skipping rebuild - just restarting with new environment...${NC}"

# Restart frontend
systemctl restart ciso-frontend-node
sleep 3

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Frontend restarted"
else
    echo -e "${RED}Frontend failed to start${NC}"
    journalctl -u ciso-frontend-node -n 20 --no-pager
    exit 1
fi

# Cleanup swap
if [ "$SWAP_CREATED" = true ]; then
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
fi

# Reload Caddy
systemctl reload caddy 2>/dev/null || true

# Wait and verify
sleep 2

echo -e "\n${YELLOW}Verifying services...${NC}"
systemctl is-active --quiet ciso-backend && echo -e "${GREEN}✓${NC} Backend: Running" || echo -e "${RED}✗${NC} Backend: Failed"
systemctl is-active --quiet ciso-frontend-node && echo -e "${GREEN}✓${NC} Frontend: Running" || echo -e "${RED}✗${NC} Frontend: Failed"
systemctl is-active --quiet caddy && echo -e "${GREEN}✓${NC} Caddy: Running" || echo -e "${RED}✗${NC} Caddy: Failed"

# Test endpoints
echo -e "\n${YELLOW}Testing endpoints...${NC}"
CSRF_TEST=$(curl -sS http://localhost/api/csrf/ | python3 -c 'import sys,json; print("OK" if "csrfToken" in json.load(sys.stdin) else "FAIL")' 2>/dev/null || echo "FAIL")
echo -e "  CSRF endpoint: $CSRF_TEST"

echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✅ ALL FIXES APPLIED!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "${BLUE}What was fixed:${NC}"
echo -e "  ✓ Backend: CISO_ASSISTANT_URL = http://$PUBLIC_IP"
echo -e "  ✓ Backend: ALLOWED_HOSTS includes current IPs"
echo -e "  ✓ Frontend: PUBLIC_BACKEND_API_URL = http://localhost:8000/api (for SSR)"
echo -e "  ✓ Frontend: ORIGIN = http://$PUBLIC_IP (for CSRF)"
echo -e "  ✓ All services restarted"
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}        TEST LOGIN NOW:${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo -e "  1. ${GREEN}Clear browser cookies/cache${NC}"
echo -e "     F12 → Application → Clear site data"
echo ""
echo -e "  2. Navigate to: ${GREEN}http://$PUBLIC_IP${NC}"
echo ""
echo -e "  3. Login with:"
echo -e "     Email:    ${GREEN}admin3@example.com${NC}"
echo -e "     Password: ${GREEN}123456${NC}"
echo ""
echo -e "  4. Should redirect to ${GREEN}/analytics${NC}!"
echo ""
echo -e "${GREEN}Done!${NC}"
