#!/bin/bash
###############################################################################
# CISO Assistant - Fix Missing Translation Keys
# 
# Problem: Build fails due to missing "exporting" and "uploading" translation keys
# 
# Solution: Add missing keys to all message files
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Fix Missing Translation Keys${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

FRONTEND_DIR="/opt/ciso-assistant/frontend"
MESSAGES_DIR="${FRONTEND_DIR}/messages"

if [ ! -d "$MESSAGES_DIR" ]; then
    echo -e "${RED}Error: Messages directory not found${NC}"
    exit 1
fi

echo -e "${GREEN}✓${NC} Found messages directory"

# Add missing keys to all language files
echo -e "\n${YELLOW}Adding missing translation keys...${NC}"

for msg_file in "$MESSAGES_DIR"/*.json; do
    filename=$(basename "$msg_file")
    echo -e "  Processing $filename..."
    
    # Check if keys exist, if not add them
    if ! grep -q '"exporting"' "$msg_file"; then
        # Add exporting key before the last closing brace
        sed -i '$ d' "$msg_file"  # Remove last line (closing brace)
        echo '  "exporting": "Exporting...",' >> "$msg_file"
        echo '}' >> "$msg_file"
        echo -e "    ${GREEN}✓${NC} Added 'exporting' key"
    fi
    
    if ! grep -q '"uploading"' "$msg_file"; then
        # Add uploading key before the last closing brace
        sed -i '$ d' "$msg_file"  # Remove last line (closing brace)
        echo '  "uploading": "Uploading...",' >> "$msg_file"
        echo '}' >> "$msg_file"
        echo -e "    ${GREEN}✓${NC} Added 'uploading' key"
    fi
done

echo -e "${GREEN}✓${NC} Translation keys added to all language files"

# Now apply the hooks.server.ts fix
echo -e "\n${YELLOW}Applying hooks.server.ts fix...${NC}"
HOOKS_FILE="${FRONTEND_DIR}/src/hooks.server.ts"
BACKUP_FILE="${HOOKS_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

if [ ! -f "$HOOKS_FILE" ]; then
    echo -e "${RED}Error: hooks.server.ts not found${NC}"
    exit 1
fi

cp "$HOOKS_FILE" "$BACKUP_FILE"
sed -i '/event.cookies.set.*csrftoken/,/});/s/secure: true/secure: false/' "$HOOKS_FILE"
echo -e "${GREEN}✓${NC} Fixed csrftoken cookie in hooks.server.ts"

# Check swap
echo -e "\n${YELLOW}Checking swap...${NC}"
SWAP_FILE="/swapfile"
REQUIRED_SWAP_MB=4096
CURRENT_SWAP_MB=$(free -m | awk '/^Swap:/ {print $2}')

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
    echo -e "${GREEN}✓${NC} Swap created"
fi

# Build
echo -e "\n${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Building frontend (3-5 min)...${NC}"
echo -e "${YELLOW}==========================================${NC}"

cd "$FRONTEND_DIR"
export NODE_OPTIONS="--max-old-space-size=4096"

if pnpm build; then
    echo -e "${GREEN}✓${NC} Build successful"
else
    echo -e "${RED}Error: Build failed${NC}"
    [ "$SWAP_CREATED" = true ] && { swapoff /swapfile 2>/dev/null; rm -f /swapfile; }
    exit 1
fi

# Cleanup
if [ "$SWAP_CREATED" = true ]; then
    echo -e "\n${YELLOW}Cleaning up swap...${NC}"
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
    echo -e "${GREEN}✓${NC} Swap removed"
fi

# Restart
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
echo -e "${GREEN}✓ All Fixes Applied!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "Fixed:"
echo -e "  1. Missing translation keys (exporting, uploading)"
echo -e "  2. CSRF token cookie in hooks.server.ts"
echo -e "  3. Rebuilt frontend successfully"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. Clear browser cookies/cache"
echo -e "  2. Navigate to: http://13.251.14.119"
echo -e "  3. Login: admin3@example.com / 123456"
echo -e "  4. Should work now!"
echo ""
echo -e "${GREEN}Done!${NC}"
