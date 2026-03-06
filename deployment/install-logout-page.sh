#!/bin/bash
###############################################################################
# Install Logout Helper Page
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}Installing logout helper page...${NC}"

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Copy logout.html to frontend build directory
FRONTEND_BUILD="/opt/ciso-assistant/frontend/build/client"

if [ ! -d "$FRONTEND_BUILD" ]; then
    echo -e "${RED}Error: Frontend build directory not found${NC}"
    exit 1
fi

cp logout.html "$FRONTEND_BUILD/logout-helper.html"
chown cisoapp:cisoapp "$FRONTEND_BUILD/logout-helper.html"

echo -e "${GREEN}✓ Logout helper page installed${NC}"
echo ""
echo -e "${YELLOW}Access it at:${NC}"
echo -e "  ${GREEN}http://13.251.14.119/logout-helper.html${NC}"
echo ""
echo -e "${YELLOW}Or use browser console (F12):${NC}"
echo -e "  ${GREEN}fetch('/logout', {method: 'POST', credentials: 'include'}).then(() => location.href = '/login')${NC}"
echo ""
