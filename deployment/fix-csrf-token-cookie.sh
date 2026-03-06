#!/bin/bash
###############################################################################
# CISO Assistant - Fix CSRF Token Cookie in Frontend Hooks
# 
# Problem: CSRF token cookie also has secure:true in hooks.server.ts
# 
# Solution: Change secure:true to secure:false in hooks.server.ts
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Fix CSRF Token Cookie (hooks.server.ts)${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

FRONTEND_DIR="/opt/ciso-assistant/frontend"
HOOKS_FILE="${FRONTEND_DIR}/src/hooks.server.ts"
BACKUP_FILE="${HOOKS_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

if [ ! -f "$HOOKS_FILE" ]; then
    echo -e "${RED}Error: hooks.server.ts not found${NC}"
    exit 1
fi

echo -e "${GREEN}✓${NC} Found hooks.server.ts"

# Backup
echo -e "\n${YELLOW}Creating backup...${NC}"
cp "$HOOKS_FILE" "$BACKUP_FILE"
echo -e "${GREEN}✓${NC} Backup: $BACKUP_FILE"

# Check current state
echo -e "\n${YELLOW}Checking CSRF token cookie settings...${NC}"
grep -A5 "event.cookies.set('csrftoken'" "$HOOKS_FILE" | grep "secure:"

# Fix the secure flag in csrftoken cookie
echo -e "\n${YELLOW}Applying fix...${NC}"
sed -i '/event.cookies.set.*csrftoken/,/});/s/secure: true/secure: false/' "$HOOKS_FILE"

echo -e "${GREEN}✓${NC} Updated csrftoken cookie setting"

# Verify
echo -e "\n${YELLOW}Verifying changes...${NC}"
grep -A5 "event.cookies.set('csrftoken'" "$HOOKS_FILE" | grep "secure:"

# Check and setup swap if needed
echo -e "\n${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Checking swap memory...${NC}"
echo -e "${YELLOW}==========================================${NC}"

SWAP_FILE="/swapfile"
REQUIRED_SWAP_MB=4096
CURRENT_SWAP_MB=$(free -m | awk '/^Swap:/ {print $2}')

echo -e "Current swap: ${CURRENT_SWAP_MB}MB"
echo -e "Required swap: ${REQUIRED_SWAP_MB}MB"

SWAP_CREATED=false

if [ "$CURRENT_SWAP_MB" -lt "$REQUIRED_SWAP_MB" ]; then
    echo -e "${YELLOW}Creating ${REQUIRED_SWAP_MB}MB swap...${NC}"
    
    if [ -f "$SWAP_FILE" ]; then
        swapoff "$SWAP_FILE" 2>/dev/null || true
        rm -f "$SWAP_FILE"
    fi
    
    dd if=/dev/zero of="$SWAP_FILE" bs=1M count=$REQUIRED_SWAP_MB status=none
    chmod 600 "$SWAP_FILE"
    mkswap "$SWAP_FILE" >/dev/null
    swapon "$SWAP_FILE"
    SWAP_CREATED=true
    
    NEW_SWAP_MB=$(free -m | awk '/^Swap:/ {print $2}')
    echo -e "${GREEN}✓${NC} Swap: ${NEW_SWAP_MB}MB"
else
    echo -e "${GREEN}✓${NC} Sufficient swap"
fi

# Rebuild frontend
echo -e "\n${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Rebuilding frontend...${NC}"
echo -e "${YELLOW}==========================================${NC}"

cd "$FRONTEND_DIR"
export NODE_OPTIONS="--max-old-space-size=4096"

if pnpm build; then
    echo -e "${GREEN}✓${NC} Build successful"
else
    echo -e "${RED}Error: Build failed${NC}"
    cp "$BACKUP_FILE" "$HOOKS_FILE"
    [ "$SWAP_CREATED" = true ] && { swapoff /swapfile 2>/dev/null; rm -f /swapfile; }
    exit 1
fi

# Cleanup swap
if [ "$SWAP_CREATED" = true ]; then
    echo -e "\n${YELLOW}Cleaning up swap...${NC}"
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
    echo -e "${GREEN}✓${NC} Swap removed"
fi

# Restart frontend
echo -e "\n${YELLOW}Restarting frontend...${NC}"
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Frontend running"
else
    echo -e "${RED}Error: Frontend failed${NC}"
    exit 1
fi

echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✓ CSRF Token Cookie Fixed!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "Fixed: hooks.server.ts csrftoken cookie secure flag"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. Clear browser cookies/cache (IMPORTANT!)"
echo -e "  2. Navigate to your site"
echo -e "  3. Try login: admin3@example.com / 123456"
echo -e "  4. Should work now!"
echo ""
echo -e "${YELLOW}Backup:${NC} $BACKUP_FILE"
echo ""
echo -e "${GREEN}Done!${NC}"
