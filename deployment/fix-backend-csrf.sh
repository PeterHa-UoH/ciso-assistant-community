#!/bin/bash
###############################################################################
# CISO Assistant - Fix Backend CSRF Configuration
# 
# Problem: "Cross-site POST form submissions are forbidden" error
# 
# Solution: Update backend .env with current EC2 public IP/DNS
#
# Usage: Run this script on EC2 via SSM or SSH
###############################################################################

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}==========================================${NC}"
echo -e "${YELLOW}CISO Assistant - Fix Backend CSRF Config${NC}"
echo -e "${YELLOW}==========================================${NC}"
echo ""

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: This script must be run as root or with sudo${NC}"
   exit 1
fi

# Get current public IP and DNS from EC2 metadata
echo -e "${YELLOW}Getting current EC2 public IP/DNS from metadata service...${NC}"

TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null)

if [ -z "$TOKEN" ]; then
    echo -e "${RED}Error: Failed to get IMDSv2 token. Are you on EC2?${NC}"
    exit 1
fi

PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
    http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)

PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
    http://169.254.169.254/latest/meta-data/public-hostname 2>/dev/null)

PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
    http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)

echo -e "${GREEN}✓${NC} Current EC2 Information:"
echo -e "  Public IP:   ${PUBLIC_IP}"
echo -e "  Public DNS:  ${PUBLIC_DNS}"
echo -e "  Private IP:  ${PRIVATE_IP}"

# Backend .env file
BACKEND_ENV="/opt/ciso-assistant/backend/.env"

if [ ! -f "$BACKEND_ENV" ]; then
    echo -e "${RED}Error: Backend .env not found: $BACKEND_ENV${NC}"
    exit 1
fi

# Create backup
BACKUP_FILE="${BACKEND_ENV}.backup-$(date +%Y%m%d-%H%M%S)"
echo -e "\n${YELLOW}Creating backup...${NC}"
cp "$BACKEND_ENV" "$BACKUP_FILE"
echo -e "${GREEN}✓${NC} Backup created: $BACKUP_FILE"

# Show current configuration
echo -e "\n${YELLOW}Current backend configuration:${NC}"
grep -E "^ALLOWED_HOSTS=|^CSRF_TRUSTED_ORIGINS=|^CISO_ASSISTANT_URL=" "$BACKEND_ENV" || echo "  (not found)"

# Build new configuration values
# Include localhost, current IPs, and keep existing values
ALLOWED_HOSTS="127.0.0.1,localhost,::1,${PRIVATE_IP},${PUBLIC_IP},${PUBLIC_DNS}"
CSRF_TRUSTED_ORIGINS="http://${PUBLIC_DNS},http://${PUBLIC_IP}"
CISO_ASSISTANT_URL="http://${PUBLIC_DNS}"

echo -e "\n${YELLOW}Updating configuration...${NC}"

# Update or add ALLOWED_HOSTS
if grep -q "^ALLOWED_HOSTS=" "$BACKEND_ENV"; then
    sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=${ALLOWED_HOSTS}|" "$BACKEND_ENV"
    echo -e "${GREEN}✓${NC} Updated ALLOWED_HOSTS"
else
    echo "ALLOWED_HOSTS=${ALLOWED_HOSTS}" >> "$BACKEND_ENV"
    echo -e "${GREEN}✓${NC} Added ALLOWED_HOSTS"
fi

# Update or add CSRF_TRUSTED_ORIGINS
if grep -q "^CSRF_TRUSTED_ORIGINS=" "$BACKEND_ENV"; then
    sed -i "s|^CSRF_TRUSTED_ORIGINS=.*|CSRF_TRUSTED_ORIGINS=${CSRF_TRUSTED_ORIGINS}|" "$BACKEND_ENV"
    echo -e "${GREEN}✓${NC} Updated CSRF_TRUSTED_ORIGINS"
else
    echo "CSRF_TRUSTED_ORIGINS=${CSRF_TRUSTED_ORIGINS}" >> "$BACKEND_ENV"
    echo -e "${GREEN}✓${NC} Added CSRF_TRUSTED_ORIGINS"
fi

# Update or add CISO_ASSISTANT_URL
if grep -q "^CISO_ASSISTANT_URL=" "$BACKEND_ENV"; then
    sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=${CISO_ASSISTANT_URL}|" "$BACKEND_ENV"
    echo -e "${GREEN}✓${NC} Updated CISO_ASSISTANT_URL"
else
    echo "CISO_ASSISTANT_URL=${CISO_ASSISTANT_URL}" >> "$BACKEND_ENV"
    echo -e "${GREEN}✓${NC} Added CISO_ASSISTANT_URL"
fi

# Show new configuration
echo -e "\n${YELLOW}New backend configuration:${NC}"
grep -E "^ALLOWED_HOSTS=|^CSRF_TRUSTED_ORIGINS=|^CISO_ASSISTANT_URL=" "$BACKEND_ENV"

# Restart backend service
echo -e "\n${YELLOW}Restarting backend service...${NC}"
systemctl restart ciso-backend

sleep 3

# Check backend service status
if systemctl is-active --quiet ciso-backend; then
    echo -e "${GREEN}✓${NC} Backend service is running"
else
    echo -e "${RED}Error: Backend service failed to start${NC}"
    echo -e "${YELLOW}Restoring backup...${NC}"
    cp "$BACKUP_FILE" "$BACKEND_ENV"
    systemctl restart ciso-backend
    echo -e "${YELLOW}Check logs: sudo journalctl -u ciso-backend -n 50${NC}"
    exit 1
fi

# Reload Caddy (optional but recommended)
echo -e "\n${YELLOW}Reloading Caddy...${NC}"
if systemctl is-active --quiet caddy; then
    systemctl reload caddy
    echo -e "${GREEN}✓${NC} Caddy reloaded"
else
    echo -e "${YELLOW}Warning: Caddy is not running${NC}"
fi

# Summary
echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}✓ Backend CSRF configuration fixed!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "Updated configuration:"
echo -e "  ALLOWED_HOSTS:        ${ALLOWED_HOSTS}"
echo -e "  CSRF_TRUSTED_ORIGINS: ${CSRF_TRUSTED_ORIGINS}"
echo -e "  CISO_ASSISTANT_URL:   ${CISO_ASSISTANT_URL}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. Clear browser cookies/cache"
echo -e "  2. Navigate to: http://${PUBLIC_IP} or http://${PUBLIC_DNS}"
echo -e "  3. Try login: admin3@example.com / 123456"
echo -e "  4. Should work now!"
echo ""
echo -e "${YELLOW}Backup location:${NC} $BACKUP_FILE"
echo -e "${YELLOW}To revert:${NC} cp $BACKUP_FILE $BACKEND_ENV && systemctl restart ciso-backend"
echo ""
echo -e "${GREEN}Done!${NC}"
