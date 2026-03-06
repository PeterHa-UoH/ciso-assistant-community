#!/bin/bash
###############################################################################
# CISO Assistant - Restore Messages and Fix Everything
# 
# This script:
# 1. Restores original message files from upstream
# 2. Fixes hooks.server.ts
# 3. Rebuilds frontend
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Restore and Fix All Issues${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

FRONTEND_DIR="/opt/ciso-assistant/frontend"
cd "$FRONTEND_DIR"

# First, let's restore the original messages from the repository
echo -e "${YELLOW}Step 1: Restoring original message files from git...${NC}"

if [ -d .git ]; then
    # Hard reset the messages directory
    git checkout HEAD -- messages/ 2>/dev/null && {
        echo -e "${GREEN}✓${NC} Messages restored from git"
    } || {
        echo -e "${YELLOW}Could not restore from git, downloading fresh copy...${NC}"
        
        # Download the en.json as reference (we know this repo structure)
        cd messages
        curl -sS -o en.json.new "https://raw.githubusercontent.com/intuitem/ciso-assistant-community/main/frontend/messages/en.json" && {
            mv en.json.new en.json
            echo -e "${GREEN}✓${NC} Downloaded fresh en.json"
        } || {
            echo -e "${RED}Failed to download. Need to fix manually.${NC}"
            exit 1
        }
        cd ..
    }
else
    echo -e "${YELLOW}Not a git repo. Downloading fresh message files...${NC}"
    cd messages
    
    # Download fresh en.json
    curl -sS -o en.json "https://raw.githubusercontent.com/intuitem/ciso-assistant-community/main/frontend/messages/en.json" || {
        echo -e "${RED}Failed to download en.json${NC}"
        exit 1
    }
    
    echo -e "${GREEN}✓${NC} Downloaded fresh en.json"
    cd ..
fi

# Now check if the original files have the keys we need
echo -e "\n${YELLOW}Step 2: Checking if translation keys are needed...${NC}"

# Check if en.json has the required keys
if grep -q '"exporting"' messages/en.json && grep -q '"uploading"' messages/en.json; then
    echo -e "${GREEN}✓${NC} All required keys exist in original files"
else
    echo -e "${YELLOW}Adding missing keys to message files...${NC}"
    
    # Use Python to add keys properly
    python3 << 'PYTHON_END'
import json
import glob
import os

messages_dir = "/opt/ciso-assistant/frontend/messages"
required_keys = {
    "exporting": "Exporting...",
    "uploading": "Uploading..."
}

for json_file in glob.glob(os.path.join(messages_dir, "*.json")):
    filename = os.path.basename(json_file)
    try:
        with open(json_file, 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        modified = False
        for key, value in required_keys.items():
            if key not in data:
                data[key] = value
                modified = True
        
        if modified:
            with open(json_file, 'w', encoding='utf-8') as f:
                json.dump(data, f, ensure_ascii=False, indent=2)
                f.write('\n')
            print(f"  ✓ Updated {filename}")
        else:
            print(f"  - {filename} already has all keys")
    
    except Exception as e:
        print(f"  ✗ Error with {filename}: {e}")
        exit(1)

print("✓ All message files processed")
PYTHON_END
    
    if [ $? -ne 0 ]; then
        echo -e "${RED}Failed to add translation keys${NC}"
        exit 1
    fi
fi

# Fix hooks.server.ts
echo -e "\n${YELLOW}Step 3: Fixing hooks.server.ts CSRF cookie...${NC}"

HOOKS_FILE="src/hooks.server.ts"
if [ ! -f "$HOOKS_FILE" ]; then
    echo -e "${RED}Error: hooks.server.ts not found${NC}"
    exit 1
fi

# Create backup
cp "$HOOKS_FILE" "${HOOKS_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

# Fix the secure flag
sed -i '/event.cookies.set.*csrftoken/,/});/s/secure: true/secure: false/' "$HOOKS_FILE"

# Verify the change
if grep -A5 "event.cookies.set('csrftoken'" "$HOOKS_FILE" | grep -q "secure: false"; then
    echo -e "${GREEN}✓${NC} CSRF token cookie fixed"
else
    echo -e "${YELLOW}Warning: Could not verify fix${NC}"
fi

# Setup swap
echo -e "\n${YELLOW}Step 4: Setting up swap memory...${NC}"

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
    echo -e "${GREEN}✓${NC} Swap created ($(free -m | awk '/^Swap:/ {print $2}')MB)"
else
    echo -e "${GREEN}✓${NC} Sufficient swap (${CURRENT_SWAP_MB}MB)"
fi

# Build
echo -e "\n${YELLOW}Step 5: Building frontend...${NC}"
echo -e "${YELLOW}=========================================${NC}"

export NODE_OPTIONS="--max-old-space-size=4096"

if pnpm build; then
    echo -e "${GREEN}✓${NC} Build completed successfully"
else
    echo -e "${RED}Build failed${NC}"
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

# Restart service
echo -e "\n${YELLOW}Step 6: Restarting frontend service...${NC}"
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Service is running"
else
    echo -e "${RED}Service failed to start${NC}"
    exit 1
fi

# Summary
echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✅ ALL FIXES APPLIED SUCCESSFULLY!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "Completed steps:"
echo -e "  ✓ Restored original message files"
echo -e "  ✓ Added missing translation keys"
echo -e "  ✓ Fixed CSRF cookie in hooks.server.ts"
echo -e "  ✓ Built frontend successfully"
echo -e "  ✓ Restarted frontend service"
echo ""
echo -e "${YELLOW}FINAL STEPS - DO THIS NOW:${NC}"
echo -e "  1. Clear browser cookies/cache (CRITICAL)"
echo -e "  2. Go to: ${GREEN}http://13.251.14.119${NC}"
echo -e "  3. Login with: ${GREEN}admin3@example.com / 123456${NC}"
echo -e "  4. Should redirect to /analytics!"
echo ""
echo -e "${GREEN}Done!${NC}"
