#!/bin/bash
###############################################################################
# CISO Assistant - Complete Deployment (All Phases)
# Master orchestration script
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

DEPLOY_DIR="/opt/ciso-assistant/ciso-assistant-community/deployment"

echo -e "${BLUE}================================================================${NC}"
echo -e "${BLUE}  CISO Assistant - Complete Deployment${NC}"
echo -e "${BLUE}================================================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Check if base setup was completed
if [ ! -f /opt/ciso-assistant/.ip-config ]; then
    echo -e "${RED}Error: Base setup not completed. Run fresh-deploy-base-setup.sh first${NC}"
    exit 1
fi

source /opt/ciso-assistant/.ip-config

echo -e "${GREEN}Starting deployment...${NC}"
echo -e "Public IP:  ${YELLOW}$PUBLIC_IP${NC}"
echo -e "Private IP: ${YELLOW}$PRIVATE_IP${NC}"
echo ""

START_TIME=$(date +%s)

#######################################
# Phase 2.1: Database
#######################################
echo -e "\n${BLUE}▶ Phase 2.1: Database Setup${NC}"
if [ -f "$DEPLOY_DIR/02-database-setup.sh" ]; then
    bash "$DEPLOY_DIR/02-database-setup.sh"
else
    echo -e "${RED}✗ Script not found: 02-database-setup.sh${NC}"
    exit 1
fi

#######################################
# Phase 2.2: Backend
#######################################
echo -e "\n${BLUE}▶ Phase 2.2: Backend Deployment${NC}"
if [ -f "$DEPLOY_DIR/03-backend-deploy.sh" ]; then
    bash "$DEPLOY_DIR/03-backend-deploy.sh"
else
    echo -e "${RED}✗ Script not found: 03-backend-deploy.sh${NC}"
    exit 1
fi

#######################################
# Phase 2.3: Frontend
#######################################
echo -e "\n${BLUE}▶ Phase 2.3: Frontend Deployment${NC}"
if [ -f "$DEPLOY_DIR/04-frontend-deploy.sh" ]; then
    bash "$DEPLOY_DIR/04-frontend-deploy.sh"
else
    echo -e "${RED}✗ Script not found: 04-frontend-deploy.sh${NC}"
    exit 1
fi

#######################################
# Phase 2.4: Caddy
#######################################
echo -e "\n${BLUE}▶ Phase 2.4: Caddy Setup${NC}"
if [ -f "$DEPLOY_DIR/05-caddy-setup.sh" ]; then
    bash "$DEPLOY_DIR/05-caddy-setup.sh"
else
    echo -e "${RED}✗ Script not found: 05-caddy-setup.sh${NC}"
    exit 1
fi

#######################################
# Final Verification
#######################################
echo -e "\n${BLUE}▶ Final Verification${NC}"
echo ""

echo -e "${YELLOW}Checking services...${NC}"
for service in postgresql ciso-backend ciso-frontend-node caddy; do
    if systemctl is-active --quiet $service; then
        echo -e "  ${GREEN}✓${NC} $service: Running"
    else
        echo -e "  ${RED}✗${NC} $service: Not running"
    fi
done

echo -e "\n${YELLOW}Testing endpoints...${NC}"

# Backend API
if curl -sS -f http://localhost:8000/api/csrf/ >/dev/null 2>&1; then
    echo -e "  ${GREEN}✓${NC} Backend API: Responding"
else
    echo -e "  ${RED}✗${NC} Backend API: Not responding"
fi

# Frontend
if curl -sS -f http://localhost:3000/ >/dev/null 2>&1; then
    echo -e "  ${GREEN}✓${NC} Frontend: Responding"
else
    echo -e "  ${YELLOW}⚠${NC} Frontend: May need more time"
fi

# Caddy proxy
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://localhost/ 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
    echo -e "  ${GREEN}✓${NC} Caddy proxy: HTTP $HTTP_CODE"
else
    echo -e "  ${YELLOW}⚠${NC} Caddy proxy: HTTP $HTTP_CODE"
fi

# Public IP
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://$PUBLIC_IP/ 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
    echo -e "  ${GREEN}✓${NC} Public IP: HTTP $HTTP_CODE"
else
    echo -e "  ${YELLOW}⚠${NC} Public IP: HTTP $HTTP_CODE (check security group)"
fi

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))
MINUTES=$((DURATION / 60))
SECONDS=$((DURATION % 60))

# Generate final summary documentation
cat > /opt/ciso-assistant/.deployment-log/99-deployment-summary.md << EOF
# CISO Assistant - Deployment Summary

## Deployment Information
- Date: $(date)
- Duration: ${MINUTES}m ${SECONDS}s
- Status: Complete

## Instance Details
- Public IP: $PUBLIC_IP
- Private IP: $PRIVATE_IP
- Instance Type: t3.xlarge
- OS: Amazon Linux 2023

## Components Deployed
- ✓ PostgreSQL 15
- ✓ Django Backend (Gunicorn)
- ✓ SvelteKit Frontend (Node.js)
- ✓ Caddy Reverse Proxy

## Access Information
- **Public URL**: http://$PUBLIC_IP
- **Private URL**: http://$PRIVATE_IP (when in VPC)
- **Admin User**: admin@ciso-assistant.local
- **Admin Password**: ChangeMe123! (CHANGE THIS!)

## Service Status
\`\`\`bash
sudo systemctl status postgresql
sudo systemctl status ciso-backend
sudo systemctl status ciso-frontend-node
sudo systemctl status caddy
\`\`\`

## Important Files
- IP Config: /opt/ciso-assistant/.ip-config
- DB Credentials: /opt/ciso-assistant/.db-credentials
- Backend Env: /opt/ciso-assistant/ciso-assistant-community/backend/.env
- Caddy Config: /etc/caddy/Caddyfile

## Next Steps
1. Access http://$PUBLIC_IP in browser
2. Login with admin@ciso-assistant.local / ChangeMe123!
3. **CHANGE ADMIN PASSWORD** immediately
4. Configure email settings in backend .env
5. Review security settings
6. Setup SSL/TLS certificate (for HTTPS)

## IP Migration
When moving to internal network:
\`\`\`bash
sudo /opt/ciso-assistant/ciso-assistant-community/deployment/update-ip-address.sh
\`\`\`

## Logs Location
- Backend: /var/log/ciso-assistant/backend-*.log
- Frontend: /var/log/ciso-assistant/frontend*.log
- Caddy: /var/log/caddy/access.log
- System: journalctl -u SERVICE_NAME

## Documentation
- Complete docs: /opt/ciso-assistant/.deployment-log/
- Repository: /opt/ciso-assistant/ciso-assistant-community/

## Support Commands
\`\`\`bash
# Check all services
sudo systemctl status ciso-*

# View logs
sudo journalctl -u ciso-backend -f
sudo journalctl -u ciso-frontend-node -f
sudo journalctl -u caddy -f

# Restart all services
sudo systemctl restart ciso-backend ciso-frontend-node caddy
\`\`\`

## Backup
Database backup command:
\`\`\`bash
sudo -u postgres pg_dump ciso_assistant > /opt/ciso-assistant/backups/db-\$(date +%Y%m%d).sql
\`\`\`

---
Deployed successfully on $(date)
EOF

echo -e "\n${GREEN}================================================================${NC}"
echo -e "${GREEN}✅ DEPLOYMENT COMPLETE!${NC}"
echo -e "${GREEN}================================================================${NC}"
echo ""
echo -e "${BLUE}Access your CISO Assistant:${NC}"
echo -e "  Public URL:  ${YELLOW}http://$PUBLIC_IP${NC}"
echo -e "  Private URL: ${YELLOW}http://$PRIVATE_IP${NC} (when in VPC)"
echo ""
echo -e "${BLUE}Admin Login:${NC}"
echo -e "  Email:    ${YELLOW}admin@ciso-assistant.local${NC}"
echo -e "  Password: ${YELLOW}ChangeMe123!${NC} ${RED}(CHANGE THIS!)${NC}"
echo ""
echo -e "${BLUE}Documentation:${NC}"
echo -e "  ${YELLOW}/opt/ciso-assistant/.deployment-log/${NC}"
echo ""
echo -e "${BLUE}Deployment Time:${NC} ${YELLOW}${MINUTES}m ${SECONDS}s${NC}"
echo ""
echo -e "${GREEN}Ready to use!${NC} 🎉"
echo ""
