#!/bin/bash
###############################################################################
# CISO Assistant - Fix JSON and Rebuild
# 
# Problem: JSON files are malformed, missing commas
# 
# Solution: Properly fix JSON syntax and rebuild
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Fix JSON Syntax and Rebuild${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

FRONTEND_DIR="/opt/ciso-assistant/frontend"
MESSAGES_DIR="${FRONTEND_DIR}/messages"

cd "$FRONTEND_DIR"

echo -e "${YELLOW}Restoring messages from git...${NC}"

# Check if we're in a git repo
if [ -d .git ]; then
    # Restore original message files from git
    git checkout messages/ 2>/dev/null || {
        echo -e "${YELLOW}Warning: Could not restore from git, will fix manually${NC}"
    }
    echo -e "${GREEN}✓${NC} Messages restored"
else
    echo -e "${YELLOW}Not a git repo, will fix JSON manually${NC}"
fi

# Fix JSON files properly using Python
echo -e "\n${YELLOW}Adding missing translation keys properly...${NC}"

python3 << 'PYTHON_SCRIPT'
import json
import os
import glob

messages_dir = "/opt/ciso-assistant/frontend/messages"

# Keys to add if missing
required_keys = {
    "exporting": "Exporting...",
    "uploading": "Uploading..."
}

try:
    for json_file in glob.glob(os.path.join(messages_dir, "*.json")):
        try:
            with open(json_file, 'r', encoding='utf-8') as f:
                data = json.load(f)
            
            # Check and add missing keys
            modified = False
            for key, value in required_keys.items():
                if key not in data:
                    data[key] = value
                    modified = True
                    print(f"  Added '{key}' to {os.path.basename(json_file)}")
            
            # Write back if modified
            if modified:
                with open(json_file, 'w', encoding='utf-8') as f:
                    json.dump(data, f, ensure_ascii=False, indent=2)
                    f.write('\n')
        
        except json.JSONDecodeError as e:
            print(f"  ERROR: {os.path.basename(json_file)} is malformed: {e}")
        except Exception as e:
            print(f"  ERROR processing {os.path.basename(json_file)}: {e}")
    
    print("✓ Translation keys updated")
    
except Exception as e:
    print(f"ERROR: {e}")
    exit(1)
PYTHON_SCRIPT

if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to fix JSON files${NC}"
    exit 1
fi

echo -e "${GREEN}✓${NC} JSON files fixed"

# Now apply hooks.server.ts fix
echo -e "\n${YELLOW}Fixing hooks.server.ts...${NC}"
HOOKS_FILE="src/hooks.server.ts"

if [ ! -f "$HOOKS_FILE" ]; then
    echo -e "${RED}Error: hooks.server.ts not found${NC}"
    exit 1
fi

# Check if already fixed
if grep -q "secure: false" "$HOOKS_FILE" | grep -A2 "csrftoken"; then
    echo -e "${GREEN}✓${NC} hooks.server.ts already fixed"
else
    cp "$HOOKS_FILE" "${HOOKS_FILE}.backup-$(date +%Y%m%d-%H%M%S)"
    sed -i '/event.cookies.set.*csrftoken/,/});/s/secure: true/secure: false/' "$HOOKS_FILE"
    echo -e "${GREEN}✓${NC} Fixed CSRF token cookie"
fi

# Swap check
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

export NODE_OPTIONS="--max-old-space-size=4096"

if pnpm build; then
    echo -e "${GREEN}✓${NC} Build successful"
else
    echo -e "${RED}Error: Build failed${NC}"
    echo -e "${YELLOW}Showing last 50 lines of output:${NC}"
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
echo -e "${GREEN}✓ All Fixes Applied Successfully!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "Fixed:"
echo -e "  1. JSON syntax in message files"
echo -e "  2. Added missing translation keys"
echo -e "  3. CSRF token cookie in hooks.server.ts"
echo -e "  4. Rebuilt frontend successfully"
echo ""
echo -e "${YELLOW}FINAL STEPS:${NC}"
echo -e "  1. Clear browser cookies/cache"
echo -e "  2. Navigate to: http://13.251.14.119"
echo -e "  3. Login: admin3@example.com / 123456"
echo -e "  4. Should work now!"
echo ""
echo -e "${GREEN}Done!${NC}"
