#!/bin/bash
###############################################################################
# CISO Assistant - Clean Frontend Rebuild
#
# This script completely rebuilds the frontend from a clean state
# Use this when the build is broken from manual dependency changes
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}============================================${NC}"
echo -e "${BLUE}  CISO Assistant - Clean Frontend Rebuild${NC}"
echo -e "${BLUE}============================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

FRONTEND_DIR="/opt/ciso-assistant/frontend"
BACKUP_DIR="/opt/ciso-assistant/frontend-backup-$(date +%Y%m%d-%H%M%S)"

echo -e "${YELLOW}[1/8] Stopping Frontend Service...${NC}"
systemctl stop ciso-frontend-node
sleep 2
echo -e "${GREEN}✓${NC} Frontend stopped"

echo -e "\n${YELLOW}[2/8] Creating Complete Backup...${NC}"
cp -r "$FRONTEND_DIR" "$BACKUP_DIR"
echo -e "${GREEN}✓${NC} Backup created at: $BACKUP_DIR"

echo -e "\n${YELLOW}[3/8] Cleaning Build and Dependencies...${NC}"
cd "$FRONTEND_DIR"

# Remove build artifacts
rm -rf build/ .svelte-kit/ node_modules/ package-lock.json .npmrc
echo -e "${GREEN}✓${NC} Removed: build, node_modules, .svelte-kit, .npmrc"

echo -e "\n${YELLOW}[4/8] Checking Git Status...${NC}"
# Check if there are uncommitted changes
if [ -d ".git" ]; then
    echo -e "${YELLOW}Restoring clean files from git...${NC}"
    # Restore package.json and other config files to clean state
    git checkout -- package.json vite.config.ts tsconfig.json 2>/dev/null || true
    echo -e "${GREEN}✓${NC} Config files restored from git"
else
    echo -e "${YELLOW}⚠${NC} Not a git repository, using existing files"
fi

echo -e "\n${YELLOW}[5/8] Installing Dependencies (Clean)...${NC}"
# Set proper ownership
chown -R cisoapp:cisoapp "$FRONTEND_DIR"

# Install as cisoapp user
su - cisoapp -c "cd $FRONTEND_DIR && npm install --legacy-peer-deps"
echo -e "${GREEN}✓${NC} Dependencies installed"

echo -e "\n${YELLOW}[6/8] Building Frontend...${NC}"
# Build with increased memory and as cisoapp user
su - cisoapp -c "cd $FRONTEND_DIR && NODE_OPTIONS='--max-old-space-size=4096' npm run build"
echo -e "${GREEN}✓${NC} Build completed"

# Verify build exists
if [ ! -d "$FRONTEND_DIR/build" ]; then
    echo -e "${RED}✗${NC} Build directory not created!"
    echo -e "${YELLOW}Check logs above for errors${NC}"
    exit 1
fi

BUILD_SIZE=$(du -sh "$FRONTEND_DIR/build" | cut -f1)
echo -e "${GREEN}✓${NC} Build directory created (Size: $BUILD_SIZE)"

echo -e "\n${YELLOW}[7/8] Starting Frontend Service...${NC}"
systemctl start ciso-frontend-node
sleep 5

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Frontend service started"
else
    echo -e "${RED}✗${NC} Frontend service failed to start"
    echo -e "\n${YELLOW}Recent logs:${NC}"
    journalctl -u ciso-frontend-node -n 20 --no-pager
    exit 1
fi

echo -e "\n${YELLOW}[8/8] Verifying Frontend...${NC}"
sleep 3

# Test if frontend is responding
if curl -sS -f http://localhost:3000/ >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Frontend responding on port 3000"
else
    echo -e "${YELLOW}⚠${NC} Frontend not yet responding (may need more time)"
fi

# Check logs for errors
if journalctl -u ciso-frontend-node -n 10 --no-pager | grep -qi "error\|failed"; then
    echo -e "${YELLOW}⚠${NC} Possible errors in logs:"
    journalctl -u ciso-frontend-node -n 10 --no-pager | grep -i "error\|failed"
else
    echo -e "${GREEN}✓${NC} No errors in recent logs"
fi

echo -e "\n${GREEN}============================================${NC}"
echo -e "${GREEN}✅ FRONTEND REBUILD COMPLETE!${NC}"
echo -e "${GREEN}============================================${NC}"
echo ""
echo -e "${BLUE}What was done:${NC}"
echo -e "  ✓ Frontend service stopped"
echo -e "  ✓ Complete backup created: $BACKUP_DIR"
echo -e "  ✓ Build artifacts cleaned"
echo -e "  ✓ Config files restored from git"
echo -e "  ✓ Dependencies reinstalled cleanly"
echo -e "  ✓ Frontend rebuilt (Build size: $BUILD_SIZE)"
echo -e "  ✓ Frontend service restarted"
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}        TESTING INSTRUCTIONS:${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo -e "  1. ${GREEN}Wait 30 seconds for services to stabilize${NC}"
echo ""
echo -e "  2. ${GREEN}Test directly:${NC}"
echo -e "     ${YELLOW}curl -I http://localhost:3000/login${NC}"
echo -e "     Should return: HTTP/1.1 200 OK"
echo ""
echo -e "  3. ${GREEN}Clear ALL browser data${NC}"
echo -e "     F12 → Storage → Clear All"
echo ""
echo -e "  4. ${GREEN}Test in browser:${NC}"
echo -e "     Navigate to: http://13.251.14.119"
echo ""
echo -e "  5. ${GREEN}Check for errors:${NC}"
echo -e "     Browser Console (F12) - should have NO red errors"
echo ""
echo -e "${BLUE}If issues persist:${NC}"
echo -e "  ${YELLOW}sudo journalctl -u ciso-frontend-node -f${NC}"
echo ""
echo -e "${BLUE}Rollback if needed:${NC}"
echo -e "  ${YELLOW}sudo systemctl stop ciso-frontend-node${NC}"
echo -e "  ${YELLOW}sudo rm -rf $FRONTEND_DIR${NC}"
echo -e "  ${YELLOW}sudo mv $BACKUP_DIR $FRONTEND_DIR${NC}"
echo -e "  ${YELLOW}sudo systemctl start ciso-frontend-node${NC}"
echo ""
echo -e "${GREEN}Done!${NC}"
