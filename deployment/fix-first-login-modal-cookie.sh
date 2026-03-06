#!/bin/bash
###############################################################################
# Fix show_first_login_modal Cookie - Change secure: true to secure: false
#
# This cookie prevents the popover menu (logout button) from working over HTTP
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE}  Fix First Login Modal Cookie${NC}"
echo -e "${BLUE}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

LOGIN_FILE="/opt/ciso-assistant/frontend/src/routes/(authentication)/login/+page.server.ts"

if [ ! -f "$LOGIN_FILE" ]; then
    echo -e "${RED}Error: File not found: $LOGIN_FILE${NC}"
    exit 1
fi

echo -e "${YELLOW}[1/3] Backing up login page...${NC}"
cp "$LOGIN_FILE" "${LOGIN_FILE}.backup-first-login-$(date +%Y%m%d-%H%M%S)"
echo -e "${GREEN}✓${NC} Backup created"

echo -e "\n${YELLOW}[2/3] Fixing show_first_login_modal cookie...${NC}"

# Fix the show_first_login_modal cookie at line 116-121
sed -i "116,121s/secure: true/secure: false/" "$LOGIN_FILE"

echo -e "${GREEN}✓${NC} Cookie fixed"
echo -e "\n${YELLOW}Verifying changes:${NC}"
sed -n '116,121p' "$LOGIN_FILE"

echo -e "\n${YELLOW}[3/3] Rebuilding frontend...${NC}"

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

# Build as cisoapp user
echo -e "  Building frontend (this takes 2-3 minutes)..."
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/frontend && /home/cisoapp/.local/bin/poetry run npm run build" 2>&1 | tail -5

if [ "${PIPESTATUS[0]}" -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Frontend built successfully"
else
    echo -e "${RED}✗${NC} Build failed"
    exit 1
fi

# Cleanup swap
if [ "$SWAP_CREATED" = true ]; then
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
fi

echo -e "\n${YELLOW}[4/4] Restarting frontend service...${NC}"
systemctl restart ciso-frontend-node
sleep 3

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Frontend restarted"
else
    echo -e "${RED}✗${NC} Frontend failed to start"
    journalctl -u ciso-frontend-node -n 20 --no-pager
    exit 1
fi

echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✅ Cookie Fixed!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo -e "  1. ${GREEN}Clear browser cookies/cache${NC}"
echo -e "     F12 → Application → Clear site data"
echo -e "  2. ${GREEN}Refresh the page${NC}"
echo -e "  3. ${GREEN}Login again${NC}"
echo -e "  4. The three-dots menu should now work!"
echo ""
echo -e "${GREEN}Done!${NC}"
