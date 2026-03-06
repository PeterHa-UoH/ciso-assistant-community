#!/bin/bash
###############################################################################
# CISO Assistant - Phase 2.3: Frontend Deployment
# SvelteKit build and deployment
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Phase 2.3: Frontend Deployment${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Source IP config
source /opt/ciso-assistant/.ip-config

FRONTEND_DIR="/opt/ciso-assistant/ciso-assistant-community/frontend"

echo -e "${YELLOW}[1/6] Installing Node.js dependencies...${NC}"
cd "$FRONTEND_DIR"
sudo -u cisoapp npm install --legacy-peer-deps
echo -e "${GREEN}✓${NC} Dependencies installed"

echo -e "\n${YELLOW}[2/6] Building frontend (this takes 5-10 minutes)...${NC}"
cd "$FRONTEND_DIR"
sudo -u cisoapp NODE_OPTIONS='--max-old-space-size=4096' npm run build
echo -e "${GREEN}✓${NC} Build completed"

# Verify build
if [ ! -d "$FRONTEND_DIR/build" ]; then
    echo -e "${RED}✗${NC} Build directory not created!"
    exit 1
fi

BUILD_SIZE=$(du -sh "$FRONTEND_DIR/build" | cut -f1)
echo -e "${GREEN}✓${NC} Build size: $BUILD_SIZE"

echo -e "\n${YELLOW}[3/6] Creating systemd service...${NC}"
cat > /etc/systemd/system/ciso-frontend-node.service << EOF
[Unit]
Description=CISO Assistant Frontend (SvelteKit adapter-node)
After=network.target ciso-backend.service
Wants=ciso-backend.service

[Service]
Type=simple
User=cisoapp
Group=cisoapp
WorkingDirectory=$FRONTEND_DIR
Environment="NODE_ENV=production"
Environment="PORT=3000"
Environment="PUBLIC_BACKEND_API_URL=http://localhost:8000/api"
Environment="ORIGIN=http://$ACTIVE_IP"
Environment="NODE_OPTIONS=--max-old-space-size=4096"
ExecStart=/usr/bin/node $FRONTEND_DIR/build/index.js
StandardOutput=append:/var/log/ciso-assistant/frontend.log
StandardError=append:/var/log/ciso-assistant/frontend-error.log
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

echo -e "${GREEN}✓${NC} Systemd service created"

echo -e "\n${YELLOW}[4/6] Starting frontend service...${NC}"
systemctl daemon-reload
systemctl enable ciso-frontend-node
systemctl start ciso-frontend-node
sleep 5

if systemctl is-active --quiet ciso-frontend-node; then
    echo -e "${GREEN}✓${NC} Frontend service running"
else
    echo -e "${RED}✗${NC} Frontend service failed to start"
    journalctl -u ciso-frontend-node -n 20 --no-pager
    exit 1
fi

echo -e "\n${YELLOW}[5/6] Testing frontend...${NC}"
sleep 3
if curl -sS -f http://localhost:3000/ >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Frontend responding on port 3000"
else
    echo -e "${YELLOW}⚠${NC} Frontend may need more time to start"
fi

echo -e "\n${YELLOW}[6/6] Creating documentation...${NC}"
cat > /opt/ciso-assistant/.deployment-log/04-frontend.md << EOF
# Frontend Deployment

## Build Information
- Node.js: $(node --version)
- NPM: $(npm --version)
- Build Size: $BUILD_SIZE
- Build Location: $FRONTEND_DIR/build

## Service Configuration
- Name: ciso-frontend-node.service
- Port: 3000
- Backend API: http://localhost:8000/api
- Origin: http://$ACTIVE_IP

## Environment Variables
- NODE_ENV=production
- PORT=3000
- PUBLIC_BACKEND_API_URL=http://localhost:8000/api
- ORIGIN=http://$ACTIVE_IP

## Logs
- Output: /var/log/ciso-assistant/frontend.log
- Errors: /var/log/ciso-assistant/frontend-error.log

## Service Commands
\`\`\`bash
sudo systemctl status ciso-frontend-node
sudo systemctl restart ciso-frontend-node
sudo journalctl -u ciso-frontend-node -f
\`\`\`

## Rebuild Frontend
\`\`\`bash
cd $FRONTEND_DIR
sudo -u cisoapp npm run build
sudo systemctl restart ciso-frontend-node
\`\`\`

## Deployed: $(date)
EOF

echo -e "${GREEN}✓${NC} Documentation created"

echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}✅ FRONTEND DEPLOYMENT COMPLETE!${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "Frontend: ${YELLOW}http://localhost:3000${NC}"
echo -e "Build Size: ${YELLOW}$BUILD_SIZE${NC}"
echo ""
