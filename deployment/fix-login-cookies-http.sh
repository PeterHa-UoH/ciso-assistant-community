#!/bin/bash
###############################################################################
# CISO Assistant - Fix Login Cookie Secure Flag for HTTP Deployment
# 
# Problem: Login succeeds but redirect fails because cookies set with 
#          secure:true are not sent over HTTP connections.
# 
# Solution: Change secure:true to secure:false in login handler
#
# Usage: Run this script on EC2 via SSM or SSH
###############################################################################

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
FRONTEND_DIR="/opt/ciso-assistant/frontend"
LOGIN_FILE="${FRONTEND_DIR}/src/routes/(authentication)/login/+page.server.ts"
BACKUP_FILE="${LOGIN_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}CISO Assistant - Fix Login Cookies for HTTP${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

# Check if running as root or with sudo
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: This script must be run as root or with sudo${NC}"
   exit 1
fi

# Verify frontend directory exists
if [ ! -d "$FRONTEND_DIR" ]; then
    echo -e "${RED}Error: Frontend directory not found: $FRONTEND_DIR${NC}"
    exit 1
fi

# Verify login file exists
if [ ! -f "$LOGIN_FILE" ]; then
    echo -e "${RED}Error: Login file not found: $LOGIN_FILE${NC}"
    exit 1
fi

echo -e "${GREEN}✓${NC} Found frontend directory and login file"

# Create backup
echo -e "\n${YELLOW}Creating backup...${NC}"
cp "$LOGIN_FILE" "$BACKUP_FILE"
echo -e "${GREEN}✓${NC} Backup created: $BACKUP_FILE"

# Check current state
echo -e "\n${YELLOW}Checking current cookie settings...${NC}"
SECURE_COUNT=$(grep -c "secure: true" "$LOGIN_FILE" || true)
echo -e "  Found ${SECURE_COUNT} instances of 'secure: true'"

if [ "$SECURE_COUNT" -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Cookies already configured for HTTP (secure: false)"
    echo -e "${YELLOW}No changes needed. Exiting.${NC}"
    exit 0
fi

# Apply fix - replace secure: true with secure: false in cookie settings
echo -e "\n${YELLOW}Applying fix...${NC}"
sed -i 's/secure: true/secure: false/g' "$LOGIN_FILE"

# Verify changes
NEW_SECURE_COUNT=$(grep -c "secure: true" "$LOGIN_FILE" || true)
FALSE_COUNT=$(grep -c "secure: false" "$LOGIN_FILE" || true)

echo -e "${GREEN}✓${NC} Changes applied:"
echo -e "  - Remaining 'secure: true': ${NEW_SECURE_COUNT}"
echo -e "  - Now 'secure: false': ${FALSE_COUNT}"

# Show diff
echo -e "\n${YELLOW}Changes made:${NC}"
diff -u "$BACKUP_FILE" "$LOGIN_FILE" || true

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
    echo -e "${YELLOW}Insufficient swap memory. Creating ${REQUIRED_SWAP_MB}MB swapfile...${NC}"
    
    # Turn off existing swap if any
    if [ -f "$SWAP_FILE" ]; then
        echo -e "  Disabling existing swapfile..."
        swapoff "$SWAP_FILE" 2>/dev/null || true
        rm -f "$SWAP_FILE"
    fi
    
    # Create new swapfile
    echo -e "  Creating ${REQUIRED_SWAP_MB}MB swapfile (this may take a few minutes)..."
    dd if=/dev/zero of="$SWAP_FILE" bs=1M count=$REQUIRED_SWAP_MB status=progress 2>&1 | tail -1
    chmod 600 "$SWAP_FILE"
    mkswap "$SWAP_FILE"
    swapon "$SWAP_FILE"
    SWAP_CREATED=true
    
    # Verify swap is active
    NEW_SWAP_MB=$(free -m | awk '/^Swap:/ {print $2}')
    echo -e "${GREEN}✓${NC} Swap now: ${NEW_SWAP_MB}MB"
else
    echo -e "${GREEN}✓${NC} Sufficient swap memory available"
fi

# Rebuild frontend
echo -e "\n${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Rebuilding frontend...${NC}"
echo -e "${YELLOW}==========================================${NC}"

cd "$FRONTEND_DIR"

# Set Node memory options for build
export NODE_OPTIONS="--max-old-space-size=4096"

# Check if pnpm is available
if ! command -v pnpm &> /dev/null; then
    echo -e "${RED}Error: pnpm not found${NC}"
    echo -e "${YELLOW}Attempting to use npm instead...${NC}"
    npm run build
else
    echo -e "${GREEN}✓${NC} Using pnpm to build"
    pnpm build
fi

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Frontend build completed successfully"
else
    echo -e "${RED}Error: Frontend build failed${NC}"
    echo -e "${YELLOW}Restoring backup...${NC}"
    cp "$BACKUP_FILE" "$LOGIN_FILE"
    echo -e "${YELLOW}Backup restored. Please check build errors.${NC}"
    
    # Clean up swap if we created it
    if [ "$SWAP_CREATED" = true ]; then
        echo -e "${YELLOW}Cleaning up temporary swap...${NC}"
        swapoff "$SWAP_FILE" 2>/dev/null || true
        rm -f "$SWAP_FILE"
    fi
    
    exit 1
fi

# Clean up swap if we created it temporarily
if [ "$SWAP_CREATED" = true ]; then
    echo -e "\n${YELLOW}Cleaning up temporary swapfile...${NC}"
    swapoff "$SWAP_FILE" 2>/dev/null || true
    rm -f "$SWAP_FILE"
    echo -e "${GREEN}✓${NC} Temporary swap removed"
fi

# Restart frontend service
echo -e "\n${YELLOW}Restarting frontend service...${NC}"
systemctl restart ciso-frontend-node

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Frontend service restarted successfully"
else
    echo -e "${RED}Error: Failed to restart frontend service${NC}"
    exit 1
fi

# Wait for service to be ready
echo -e "\n${YELLOW}Waiting for service to be ready...${NC}"
sleep 3

# Check service status
systemctl is-active --quiet ciso-frontend-node
if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Frontend service is running"
else
    echo -e "${RED}Error: Frontend service is not running${NC}"
    systemctl status ciso-frontend-node --no-pager
    exit 1
fi

# Summary
echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✓ Fix applied successfully!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "Changes made:"
echo -e "  1. Modified: $LOGIN_FILE"
echo -e "  2. Changed ${SECURE_COUNT} cookie settings from secure:true to secure:false"
echo -e "  3. Rebuilt frontend application"
echo -e "  4. Restarted ciso-frontend-node service"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. Clear browser cookies/cache for your site"
echo -e "  2. Try logging in again with: admin3@example.com / 123456"
echo -e "  3. Login should now redirect properly to /analytics"
echo ""
if [ "$SWAP_CREATED" = true ]; then
    echo -e "${YELLOW}Note:${NC} Temporary 4GB swap was created and removed after build"
fi
echo ""
echo -e "${YELLOW}Backup location:${NC} $BACKUP_FILE"
echo -e "${YELLOW}To revert:${NC} cp $BACKUP_FILE $LOGIN_FILE && cd $FRONTEND_DIR && pnpm build && systemctl restart ciso-frontend-node"
echo ""
echo -e "${GREEN}Done!${NC}"
