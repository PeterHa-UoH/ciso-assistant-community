#!/bin/bash
###############################################################################
# CISO Assistant - Phase 2.4: Caddy Reverse Proxy Setup
# Dual IP support (public + private)
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Phase 2.4: Caddy Setup${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Source IP config
source /opt/ciso-assistant/.ip-config

echo -e "${YELLOW}[1/4] Creating Caddyfile...${NC}"
cat > /etc/caddy/Caddyfile << 'EOF'
# CISO Assistant - Caddy Configuration
# Supports dual IP (public + private)

# Listen on all interfaces (0.0.0.0) to support both IPs
:80 {
    encode gzip

    # API requests → Django Backend
    handle /api/* {
        reverse_proxy 127.0.0.1:8000 {
            header_up Host {http.request.host}
            header_up X-Real-IP {http.request.remote.host}
            header_up X-Forwarded-For {http.request.remote}
            header_up X-Forwarded-Proto {http.request.scheme}
        }
    }

    # Static files from Django
    handle /static/* {
        root * /opt/ciso-assistant/ciso-assistant-community/backend
        file_server
    }

    handle /staticfiles/* {
        root * /opt/ciso-assistant/ciso-assistant-community/backend
        file_server
    }

    # Everything else → SvelteKit Frontend
    handle {
        reverse_proxy 127.0.0.1:3000 {
            header_up Host {http.request.host}
            header_up X-Real-IP {http.request.remote.host}
            header_up X-Forwarded-For {http.request.remote}
            header_up X-Forwarded-Proto {http.request.scheme}
        }
    }

    # Logging
    log {
        output file /var/log/caddy/access.log
        format console
    }
}
EOF

echo -e "${GREEN}✓${NC} Caddyfile created"

echo -e "\n${YELLOW}[2/4] Testing Caddy configuration...${NC}"
if caddy validate --config /etc/caddy/Caddyfile; then
    echo -e "${GREEN}✓${NC} Configuration valid"
else
    echo -e "${RED}✗${NC} Configuration invalid"
    exit 1
fi

echo -e "\n${YELLOW}[3/4] Starting Caddy...${NC}"
systemctl enable caddy
systemctl restart caddy
sleep 2

if systemctl is-active --quiet caddy; then
    echo -e "${GREEN}✓${NC} Caddy running"
else
    echo -e "${RED}✗${NC} Caddy failed to start"
    journalctl -u caddy -n 20 --no-pager
    exit 1
fi

echo -e "\n${YELLOW}[4/4] Testing endpoints...${NC}"

# Test backend through Caddy
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://localhost/api/csrf/ 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo -e "${GREEN}✓${NC} Backend API: HTTP $HTTP_CODE"
else
    echo -e "${RED}✗${NC} Backend API: HTTP $HTTP_CODE"
fi

# Test frontend through Caddy
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://localhost/login 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo -e "${GREEN}✓${NC} Frontend: HTTP $HTTP_CODE"
else
    echo -e "${YELLOW}⚠${NC} Frontend: HTTP $HTTP_CODE"
fi

# Test public IP
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://$PUBLIC_IP/ 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
    echo -e "${GREEN}✓${NC} Public IP ($PUBLIC_IP): HTTP $HTTP_CODE"
else
    echo -e "${YELLOW}⚠${NC} Public IP ($PUBLIC_IP): HTTP $HTTP_CODE"
fi

# Documentation
cat > /opt/ciso-assistant/.deployment-log/05-caddy.md << EOF
# Caddy Reverse Proxy

## Configuration
- Config File: /etc/caddy/Caddyfile
- Listen: :80 (all interfaces)
- Supports: Public IP ($PUBLIC_IP) AND Private IP ($PRIVATE_IP)

## Routing
- \`/api/*\` → Backend (127.0.0.1:8000)
- \`/static/*\` → Django static files
- Everything else → Frontend (127.0.0.1:3000)

## Access URLs
- Public: http://$PUBLIC_IP
- Private: http://$PRIVATE_IP (when in VPC)

## Logs
- Access: /var/log/caddy/access.log
- Errors: journalctl -u caddy

## Service Commands
\`\`\`bash
sudo systemctl status caddy
sudo systemctl restart caddy
sudo journalctl -u caddy -f
\`\`\`

## Test Endpoints
\`\`\`bash
curl http://localhost/api/csrf/        # Backend
curl http://localhost/login            # Frontend
curl http://$PUBLIC_IP/                # Public IP
\`\`\`

## Reload Configuration
\`\`\`bash
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl reload caddy
\`\`\`

## Deployed: $(date)
EOF

echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}✅ CADDY SETUP COMPLETE!${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "Public URL: ${YELLOW}http://$PUBLIC_IP${NC}"
echo -e "Private URL: ${YELLOW}http://$PRIVATE_IP${NC} (when in VPC)"
echo ""
