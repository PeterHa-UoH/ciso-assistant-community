#!/bin/bash
###############################################################################
# CISO Assistant - Fix Frontend Environment Variables
# 
# Problem: Frontend SSR uses localhost instead of /api for backend calls
# Solution: Set PUBLIC_BACKEND_API_URL environment variable
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}Fix Frontend Environment Variables${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Get current public IP
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname)

echo -e "${GREEN}✓${NC} Current public IP: $PUBLIC_IP"
echo -e "${GREEN}✓${NC} Current public DNS: $PUBLIC_DNS"
echo ""

# Update systemd service file to include environment variable
SERVICE_FILE="/etc/systemd/system/ciso-frontend-node.service"

if [ ! -f "$SERVICE_FILE" ]; then
    echo -e "${RED}Error: Service file not found: $SERVICE_FILE${NC}"
    exit 1
fi

echo -e "${YELLOW}Step 1: Updating frontend service environment...${NC}"

# Backup
cp "$SERVICE_FILE" "${SERVICE_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

# Check if PUBLIC_BACKEND_API_URL is already set
if grep -q "PUBLIC_BACKEND_API_URL" "$SERVICE_FILE"; then
    echo -e "  Updating existing PUBLIC_BACKEND_API_URL..."
    sed -i "s|Environment=.*PUBLIC_BACKEND_API_URL=.*|Environment=\"PORT=3030\" \"PUBLIC_BACKEND_API_URL=/api\"|" "$SERVICE_FILE"
else
    echo -e "  Adding PUBLIC_BACKEND_API_URL..."
    # Replace the PORT line with both PORT and PUBLIC_BACKEND_API_URL
    sed -i 's|Environment=PORT=3030|Environment="PORT=3030" "PUBLIC_BACKEND_API_URL=/api"|' "$SERVICE_FILE"
fi

echo -e "${GREEN}✓${NC} Service file updated"

# Show the change
echo -e "\n${YELLOW}Updated service configuration:${NC}"
grep "Environment=" "$SERVICE_FILE"

# Reload systemd and restart service
echo -e "\n${YELLOW}Step 2: Reloading systemd and restarting service...${NC}"
systemctl daemon-reload
systemctl restart ciso-frontend-node
sleep 2

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Service restarted successfully"
else
    echo -e "${RED}Error: Service failed to start${NC}"
    journalctl -u ciso-frontend-node -n 20 --no-pager
    exit 1
fi

# Verify the environment variable is set
echo -e "\n${YELLOW}Step 3: Verifying environment...${NC}"
SERVICE_PID=$(systemctl show -p MainPID --value ciso-frontend-node)
if [ "$SERVICE_PID" != "0" ]; then
    ENV_CHECK=$(tr '\0' '\n' < /proc/$SERVICE_PID/environ 2>/dev/null | grep PUBLIC_BACKEND_API_URL || echo "NOT_FOUND")
    if [ "$ENV_CHECK" != "NOT_FOUND" ]; then
        echo -e "${GREEN}✓${NC} Environment variable is set: $ENV_CHECK"
    else
        echo -e "${YELLOW}Warning: Could not verify environment variable${NC}"
    fi
fi

echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✅ Frontend Environment Fixed!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "What was fixed:"
echo -e "  ✓ Set PUBLIC_BACKEND_API_URL=/api in service"
echo -e "  ✓ Reloaded systemd configuration"
echo -e "  ✓ Restarted frontend service"
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}     NOW TEST LOGIN:${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo -e "  1. ${GREEN}Clear browser cookies/cache${NC} (CRITICAL!)"
echo -e "  2. Go to: ${GREEN}http://$PUBLIC_IP${NC}"
echo -e "  3. Login: ${GREEN}admin3@example.com / 123456${NC}"
echo -e "  4. Should work now!"
echo ""
echo -e "${GREEN}Done!${NC}"
