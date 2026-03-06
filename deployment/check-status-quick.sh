#!/bin/bash
###############################################################################
# Quick Status Check for CISO Assistant
###############################################################################

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  CISO Assistant - Quick Status${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# Get IP
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null || echo "")
if [ -n "$TOKEN" ]; then
    PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)
else
    PUBLIC_IP=$(curl -s ifconfig.me 2>/dev/null || echo "localhost")
fi

echo -e "${BLUE}Public IP:${NC} $PUBLIC_IP"
echo ""

# Check services
echo -e "${BLUE}Services:${NC}"
systemctl is-active --quiet ciso-backend 2>/dev/null && echo -e "  ${GREEN}✓${NC} Backend: Running" || echo -e "  ${RED}✗${NC} Backend: Stopped"
systemctl is-active --quiet ciso-frontend-node 2>/dev/null && echo -e "  ${GREEN}✓${NC} Frontend: Running" || echo -e "  ${RED}✗${NC} Frontend: Stopped"
systemctl is-active --quiet ciso-assistant 2>/dev/null && echo -e "  ${GREEN}✓${NC} CISO Assistant: Running" || echo -e "  ${YELLOW}⚠${NC} CISO Assistant: N/A"
systemctl is-active --quiet caddy 2>/dev/null && echo -e "  ${GREEN}✓${NC} Caddy: Running" || echo -e "  ${RED}✗${NC} Caddy: Stopped"
echo ""

# Check ports
echo -e "${BLUE}Listening Ports:${NC}"
ss -tlnp 2>/dev/null | grep -E ":(80|3000|8000)" | while read line; do
    echo "  $line"
done
echo ""

# Test endpoints
echo -e "${BLUE}Endpoint Tests:${NC}"

# Test backend directly
if curl -sS -f http://localhost:8000/api/csrf/ >/dev/null 2>&1; then
    echo -e "  ${GREEN}✓${NC} Backend API (port 8000): OK"
else
    echo -e "  ${RED}✗${NC} Backend API (port 8000): FAIL"
fi

# Test frontend directly
if curl -sS -f http://localhost:3000/ >/dev/null 2>&1; then
    echo -e "  ${GREEN}✓${NC} Frontend (port 3000): OK"
else
    echo -e "  ${YELLOW}⚠${NC} Frontend (port 3000): Not responding (may redirect)"
fi

# Test through Caddy
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://localhost/ 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
    echo -e "  ${GREEN}✓${NC} Caddy proxy (port 80): HTTP $HTTP_CODE"
else
    echo -e "  ${RED}✗${NC} Caddy proxy (port 80): HTTP $HTTP_CODE"
fi

# Test login page
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://localhost/login 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo -e "  ${GREEN}✓${NC} Login page: HTTP $HTTP_CODE (OK)"
elif [ "$HTTP_CODE" = "302" ]; then
    echo -e "  ${YELLOW}⚠${NC} Login page: HTTP $HTTP_CODE (Redirecting)"
else
    echo -e "  ${RED}✗${NC} Login page: HTTP $HTTP_CODE (ERROR)"
fi

echo ""

# Show backend config
echo -e "${BLUE}Backend Configuration:${NC}"
if [ -f /opt/ciso-assistant/backend/.env ]; then
    grep -E "^CISO_ASSISTANT_URL=|^CSRF_COOKIE_SECURE=|^SESSION_COOKIE_SECURE=" /opt/ciso-assistant/backend/.env | while read line; do
        echo "  $line"
    done
else
    echo -e "  ${RED}Backend .env not found${NC}"
fi
echo ""

# Show recent errors
echo -e "${BLUE}Recent Errors (last 5):${NC}"
sudo journalctl -u ciso-backend -u ciso-frontend-node -u caddy -p err -n 5 --no-pager 2>/dev/null || echo "  No errors found"
echo ""

echo -e "${BLUE}========================================${NC}"
echo -e "${GREEN}Access URL: http://$PUBLIC_IP${NC}"
echo -e "${BLUE}========================================${NC}"
