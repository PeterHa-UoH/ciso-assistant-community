#!/bin/bash
###############################################################################
# CISO Assistant - IP Address Migration Script
#
# Use this script when migrating to a new internal network region
# Updates all configuration files and restarts services
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Source current IP config
source /opt/ciso-assistant/.ip-config

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  CISO Assistant - IP Migration${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

echo -e "${YELLOW}Current Configuration:${NC}"
echo -e "  Public IP:  $PUBLIC_IP"
echo -e "  Private IP: $PRIVATE_IP"
echo -e "  Active IP:  $ACTIVE_IP"
echo ""

# Ask for new IP
read -p "Enter NEW IP address (or press Enter to auto-detect): " NEW_IP

if [ -z "$NEW_IP" ]; then
    # Auto-detect
    TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null || echo "")
    if [ -n "$TOKEN" ]; then
        NEW_PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)
        NEW_PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)
        echo -e "\n${GREEN}Auto-detected:${NC}"
        echo -e "  Public IP:  $NEW_PUBLIC_IP"
        echo -e "  Private IP: $NEW_PRIVATE_IP"
        read -p "Use private IP for internal network? (y/n): " USE_PRIVATE
        if [ "$USE_PRIVATE" = "y" ]; then
            NEW_IP=$NEW_PRIVATE_IP
        else
            NEW_IP=$NEW_PUBLIC_IP
        fi
    else
        echo -e "${RED}Could not auto-detect IP. Please enter manually.${NC}"
        exit 1
    fi
fi

echo -e "\n${YELLOW}Will migrate to: ${GREEN}$NEW_IP${NC}"
read -p "Continue? (y/n): " CONFIRM
if [ "$CONFIRM" != "y" ]; then
    echo "Aborted"
    exit 0
fi

echo -e "\n${YELLOW}[1/5] Creating Backup...${NC}"
BACKUP_DIR="/opt/ciso-assistant/backups/migration-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"
cp /opt/ciso-assistant/.ip-config "$BACKUP_DIR/"
cp /opt/ciso-assistant/ciso-assistant-community/backend/.env "$BACKUP_DIR/" 2>/dev/null || true
cp /etc/systemd/system/ciso-frontend-node.service "$BACKUP_DIR/" 2>/dev/null || true
echo -e "${GREEN}✓${NC} Backup created: $BACKUP_DIR"

echo -e "\n${YELLOW}[2/5] Updating IP Configuration...${NC}"
sed -i "s|^ACTIVE_IP=.*|ACTIVE_IP=$NEW_IP|" /opt/ciso-assistant/.ip-config
sed -i "s|^INTERNAL_REGION_IP=.*|INTERNAL_REGION_IP=$NEW_IP|" /opt/ciso-assistant/.ip-config
echo -e "${GREEN}✓${NC} IP config updated"

echo -e "\n${YELLOW}[3/5] Updating Backend Configuration...${NC}"
if [ -f /opt/ciso-assistant/ciso-assistant-community/backend/.env ]; then
    sed -i "s|CISO_ASSISTANT_URL=http://.*|CISO_ASSISTANT_URL=http://$NEW_IP|" /opt/ciso-assistant/ciso-assistant-community/backend/.env
    echo -e "${GREEN}✓${NC} Backend .env updated"
fi

echo -e "\n${YELLOW}[4/5] Updating Frontend Configuration...${NC}"
if [ -f /etc/systemd/system/ciso-frontend-node.service ]; then
    sed -i "s|ORIGIN=http://[0-9.]*|ORIGIN=http://$NEW_IP|" /etc/systemd/system/ciso-frontend-node.service
    echo -e "${GREEN}✓${NC} Frontend service updated"
fi

echo -e "\n${YELLOW}[5/5] Restarting Services...${NC}"
systemctl daemon-reload
systemctl restart ciso-backend 2>/dev/null || echo "Backend not running"
systemctl restart ciso-frontend-node 2>/dev/null || echo "Frontend not running"
systemctl restart caddy 2>/dev/null || echo "Caddy not running"
echo -e "${GREEN}✓${NC} Services restarted"

echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}✅ IP MIGRATION COMPLETE!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${BLUE}New Configuration:${NC}"
echo -e "  Active IP: ${GREEN}$NEW_IP${NC}"
echo -e "  Backup: ${YELLOW}$BACKUP_DIR${NC}"
echo ""
echo -e "${YELLOW}Test the new IP:${NC}"
echo -e "  curl http://$NEW_IP"
echo ""
echo -e "${YELLOW}If issues occur, rollback with:${NC}"
echo -e "  sudo cp $BACKUP_DIR/.ip-config /opt/ciso-assistant/"
echo -e "  sudo cp $BACKUP_DIR/.env /opt/ciso-assistant/ciso-assistant-community/backend/"
echo -e "  sudo /opt/ciso-assistant/ciso-assistant-community/deployment/update-ip-address.sh"
echo ""
