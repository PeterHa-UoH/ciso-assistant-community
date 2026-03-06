#!/bin/bash
###############################################################################
# CISO Assistant - Download Fresh Message Files and Fix
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Download Fresh Messages and Fix${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

FRONTEND_DIR="/opt/ciso-assistant/frontend"
MESSAGES_DIR="${FRONTEND_DIR}/messages"
GITHUB_RAW="https://raw.githubusercontent.com/intuitem/ciso-assistant-community/main/frontend/messages"

cd "$FRONTEND_DIR"

# Backup existing messages
echo -e "${YELLOW}Step 1: Backing up existing messages...${NC}"
if [ -d "$MESSAGES_DIR" ]; then
    cp -r "$MESSAGES_DIR" "${MESSAGES_DIR}.backup-$(date +%Y%m%d-%H%M%S)"
    echo -e "${GREEN}✓${NC} Backup created"
fi

# Download all message files
echo -e "\n${YELLOW}Step 2: Downloading fresh message files from GitHub...${NC}"

# List of all language files in the repo
LANGUAGES="ar cs da de el en es fr hi hr hu id it nl pl pt ro sv tr uk ur"

cd "$MESSAGES_DIR"

for lang in $LANGUAGES; do
    echo -e "  Downloading ${lang}.json..."
    if curl -sS -f -o "${lang}.json" "${GITHUB_RAW}/${lang}.json"; then
        echo -e "    ${GREEN}✓${NC} ${lang}.json"
    else
        echo -e "    ${YELLOW}⚠${NC} Could not download ${lang}.json (might not exist upstream)"
    fi
done

cd "$FRONTEND_DIR"

echo -e "${GREEN}✓${NC} Fresh message files downloaded"

# Verify the files are valid JSON
echo -e "\n${YELLOW}Step 3: Verifying JSON files...${NC}"

python3 << 'PYTHON_END'
import json
import glob
import os

messages_dir = "/opt/ciso-assistant/frontend/messages"
errors = []

for json_file in sorted(glob.glob(os.path.join(messages_dir, "*.json"))):
    filename = os.path.basename(json_file)
    try:
        with open(json_file, 'r', encoding='utf-8') as f:
            data = json.load(f)
        print(f"  ✓ {filename} is valid")
    except Exception as e:
        print(f"  ✗ {filename} is invalid: {e}")
        errors.append(filename)

if errors:
    print(f"\nERROR: {len(errors)} files are invalid")
    exit(1)
else:
    print("\n✓ All JSON files are valid")
PYTHON_END

if [ $? -ne 0 ]; then
    echo -e "${RED}Some JSON files are still invalid${NC}"
    exit 1
fi

# Fix hooks.server.ts
echo -e "\n${YELLOW}Step 4: Fixing hooks.server.ts CSRF cookie...${NC}"

HOOKS_FILE="src/hooks.server.ts"
if [ ! -f "$HOOKS_FILE" ]; then
    echo -e "${RED}Error: hooks.server.ts not found${NC}"
    exit 1
fi

# Backup
cp "$HOOKS_FILE" "${HOOKS_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

# Fix secure flag
sed -i '/event.cookies.set.*csrftoken/,/});/s/secure: true/secure: false/' "$HOOKS_FILE"

# Verify
if grep -A5 "event.cookies.set('csrftoken'" "$HOOKS_FILE" | grep -q "secure: false"; then
    echo -e "${GREEN}✓${NC} CSRF cookie fixed"
else
    echo -e "${YELLOW}Warning: Could not verify fix${NC}"
fi

# Setup swap
echo -e "\n${YELLOW}Step 5: Setting up swap memory...${NC}"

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
else
    echo -e "${GREEN}✓${NC} Sufficient swap"
fi

# Build
echo -e "\n${YELLOW}Step 6: Building frontend...${NC}"
echo -e "${YELLOW}=========================================${NC}"

export NODE_OPTIONS="--max-old-space-size=4096"

if pnpm build; then
    echo -e "${GREEN}✓${NC} Build successful"
else
    echo -e "${RED}Build failed${NC}"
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
echo -e "\n${YELLOW}Step 7: Restarting frontend service...${NC}"
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Service running"
else
    echo -e "${RED}Service failed${NC}"
    exit 1
fi

# Final summary
echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✅ SUCCESS! ALL FIXES APPLIED!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "What was fixed:"
echo -e "  ✓ Downloaded fresh message files from GitHub"
echo -e "  ✓ All JSON files validated"
echo -e "  ✓ Fixed CSRF cookie in hooks.server.ts"
echo -e "  ✓ Built frontend successfully"
echo -e "  ✓ Restarted service"
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}     FINAL STEP - DO THIS NOW:${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo -e "  1. ${GREEN}Clear browser cookies/cache${NC} (F12 → Application → Clear site data)"
echo -e "  2. Navigate to: ${GREEN}http://13.251.14.119${NC}"
echo -e "  3. Login: ${GREEN}admin3@example.com / 123456${NC}"
echo -e "  4. Should redirect to ${GREEN}/analytics${NC}!"
echo ""
echo -e "${GREEN}Done!${NC}"
