#!/bin/bash
###############################################################################
# CISO Assistant - Fix Port Mismatch Issue
#
# Root Cause: Frontend running on port 3030, Caddy proxying to port 3000
#
# This script fixes the port mismatch by setting frontend to port 3000
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}============================================${NC}"
echo -e "${BLUE}  CISO Assistant - Port Mismatch Fix${NC}"
echo -e "${BLUE}============================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

echo -e "${YELLOW}Issue Detected:${NC}"
echo -e "  Frontend service: PORT=3030"
echo -e "  Caddy proxying to: 127.0.0.1:3000"
echo -e "  ${RED}MISMATCH!${NC}"
echo ""

#######################################
# FIX: Update Frontend Service Port
#######################################
echo -e "${YELLOW}[1/2] Fixing Frontend Service Port...${NC}"

SERVICE_FILE="/etc/systemd/system/ciso-frontend-node.service"

if [ ! -f "$SERVICE_FILE" ]; then
    echo -e "${RED}Error: Service file not found: $SERVICE_FILE${NC}"
    exit 1
fi

# Backup service file
cp "$SERVICE_FILE" "${SERVICE_FILE}.backup-port-fix-$(date +%Y%m%d-%H%M%S)"
echo -e "${GREEN}✓${NC} Backup created"

# Change PORT from 3030 to 3000
sed -i 's/PORT=3030/PORT=3000/g' "$SERVICE_FILE"

echo -e "${GREEN}✓${NC} Service file updated"
echo -e "\n${YELLOW}New configuration:${NC}"
grep "Environment=" "$SERVICE_FILE"

#######################################
# Reload and Restart Services
#######################################
echo -e "\n${YELLOW}[2/2] Restarting Services...${NC}"

# Reload systemd
systemctl daemon-reload
echo -e "${GREEN}✓${NC} Systemd reloaded"

# Stop frontend to ensure clean restart
systemctl stop ciso-frontend-node
sleep 2

# Check if process is still running (shouldn't be)
if pgrep -f "node.*build" > /dev/null; then
    echo -e "${YELLOW}⚠${NC} Killing stale Node processes..."
    pkill -9 -f "node.*build" || true
    sleep 2
fi

# Start frontend
systemctl start ciso-frontend-node
echo -e "${GREEN}✓${NC} Frontend service started"

# Wait for service to start
echo -e "\n${YELLOW}Waiting for frontend to start...${NC}"
sleep 5

# Check if it's running
if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Frontend is running"
else
    echo -e "${RED}✗${NC} Frontend failed to start"
    echo -e "\n${YELLOW}Recent logs:${NC}"
    journalctl -u ciso-frontend-node -n 20 --no-pager
    exit 1
fi

# Verify port
echo -e "\n${YELLOW}Verifying port...${NC}"
sleep 2

if ss -tlnp | grep -q ":3000"; then
    echo -e "${GREEN}✓${NC} Frontend is listening on port 3000"
else
    echo -e "${RED}✗${NC} Frontend is NOT listening on port 3000"
    echo -e "\n${YELLOW}Current listening ports:${NC}"
    ss -tlnp | grep node || echo "No Node process found"
fi

# Reload Caddy to ensure clean connections
if systemctl is-active --quiet caddy; then
    systemctl reload caddy
    echo -e "${GREEN}✓${NC} Caddy reloaded"
fi

sleep 2

#######################################
# Test Endpoints
#######################################
echo -e "\n${YELLOW}Testing Endpoints...${NC}"

# Test frontend directly on port 3000
if curl -sS -f -m 5 http://localhost:3000/ >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Frontend port 3000: Responding"
else
    echo -e "${YELLOW}⚠${NC} Frontend port 3000: Not responding (may need more time)"
fi

# Test through Caddy
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" -m 5 http://localhost/ 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
    echo -e "${GREEN}✓${NC} Caddy proxy: HTTP $HTTP_CODE"
else
    echo -e "${RED}✗${NC} Caddy proxy: HTTP $HTTP_CODE"
fi

# Test login page
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" -m 5 http://localhost/login 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo -e "${GREEN}✓${NC} Login page: HTTP $HTTP_CODE (OK)"
elif [ "$HTTP_CODE" = "302" ]; then
    echo -e "${YELLOW}⚠${NC} Login page: HTTP $HTTP_CODE (Redirecting)"
else
    echo -e "${RED}✗${NC} Login page: HTTP $HTTP_CODE"
fi

echo -e "\n${GREEN}============================================${NC}"
echo -e "${GREEN}✅ PORT MISMATCH FIX COMPLETE!${NC}"
echo -e "${GREEN}============================================${NC}"
echo ""
echo -e "${BLUE}Changes Applied:${NC}"
echo -e "  ✓ Frontend service port changed: 3030 → 3000"
echo -e "  ✓ Systemd daemon reloaded"
echo -e "  ✓ Frontend service restarted"
echo -e "  ✓ Caddy reloaded"
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}        TESTING INSTRUCTIONS:${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo -e "  1. ${GREEN}Wait 30 seconds for services to stabilize${NC}"
echo ""
echo -e "  2. ${GREEN}Check service status:${NC}"
echo -e "     ${YELLOW}sudo systemctl status ciso-frontend-node${NC}"
echo ""
echo -e "  3. ${GREEN}Verify port 3000 is listening:${NC}"
echo -e "     ${YELLOW}sudo ss -tlnp | grep :3000${NC}"
echo ""
echo -e "  4. ${GREEN}Clear ALL browser data${NC}"
echo -e "     F12 → Storage/Application → Clear All"
echo ""
echo -e "  5. ${GREEN}Navigate to: http://13.251.14.119${NC}"
echo ""
echo -e "  6. ${GREEN}Should see login page without redirect loop!${NC}"
echo ""
echo -e "${BLUE}If issues persist, check logs:${NC}"
echo -e "  ${YELLOW}sudo journalctl -u ciso-frontend-node -f${NC}"
echo -e "  ${YELLOW}sudo journalctl -u caddy -f${NC}"
echo ""
echo -e "${GREEN}Done!${NC}"
