#!/bin/bash
###############################################################################
# CISO Assistant - Complete Diagnostic for Redirect Loop Issue
#
# Collects all logs, configurations, and system state for analysis
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

TIMESTAMP=$(date +%Y%m%d-%H%M%S)
DIAG_DIR="/tmp/ciso-diagnostic-$TIMESTAMP"

echo -e "${BLUE}=========================================${NC}"
echo -e "${BLUE}  CISO Assistant - System Diagnostics${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Create diagnostic directory
mkdir -p "$DIAG_DIR"/{logs,configs,tests}
cd "$DIAG_DIR"

echo -e "${YELLOW}[1/10] Collecting System Information...${NC}"
{
    echo "=== System Info ==="
    date
    echo ""
    uname -a
    echo ""
    echo "=== EC2 Metadata ==="
    TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null || echo "FAILED")
    if [ "$TOKEN" != "FAILED" ]; then
        echo "Public IP: $(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)"
        echo "Private IP: $(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)"
        echo "Public DNS: $(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname 2>/dev/null)"
    else
        echo "IMDS not available"
        echo "Public IP: $(curl -s ifconfig.me 2>/dev/null || echo 'FAILED')"
    fi
} > system-info.txt 2>&1
echo -e "${GREEN}✓${NC} System info collected"

echo -e "${YELLOW}[2/10] Checking Service Status...${NC}"
{
    echo "=== Service Status ==="
    systemctl status ciso-backend --no-pager -l || echo "Backend service check failed"
    echo ""
    echo "=== Frontend Service Status ==="
    systemctl status ciso-frontend-node --no-pager -l || echo "Frontend service check failed"
    echo ""
    echo "=== Caddy Service Status ==="
    systemctl status caddy --no-pager -l || echo "Caddy service check failed"
    echo ""
    echo "=== Docker Containers ==="
    docker ps -a || echo "Docker check failed"
} > logs/service-status.txt 2>&1
echo -e "${GREEN}✓${NC} Service status collected"

echo -e "${YELLOW}[3/10] Collecting Backend Logs...${NC}"
{
    echo "=== Backend Service Logs (Last 200 lines) ==="
    journalctl -u ciso-backend -n 200 --no-pager || echo "Failed to get backend logs"
    echo ""
    echo "=== Backend Container Logs (if running in Docker) ==="
    docker logs ciso-backend 2>&1 | tail -200 || echo "No Docker backend container"
} > logs/backend-logs.txt 2>&1
echo -e "${GREEN}✓${NC} Backend logs collected"

echo -e "${YELLOW}[4/10] Collecting Frontend Logs...${NC}"
{
    echo "=== Frontend Service Logs (Last 200 lines) ==="
    journalctl -u ciso-frontend-node -n 200 --no-pager || echo "Failed to get frontend logs"
    echo ""
    echo "=== Frontend Build Logs ==="
    [ -f /tmp/frontend-build.log ] && cat /tmp/frontend-build.log || echo "No build log found"
} > logs/frontend-logs.txt 2>&1
echo -e "${GREEN}✓${NC} Frontend logs collected"

echo -e "${YELLOW}[5/10] Collecting Caddy Logs...${NC}"
{
    echo "=== Caddy Service Logs (Last 200 lines) ==="
    journalctl -u caddy -n 200 --no-pager || echo "Failed to get Caddy logs"
    echo ""
    echo "=== Caddy Access Logs ==="
    [ -f /var/log/caddy/access.log ] && tail -200 /var/log/caddy/access.log || echo "No Caddy access log"
    echo ""
    echo "=== Caddy Error Logs ==="
    [ -f /var/log/caddy/error.log ] && tail -200 /var/log/caddy/error.log || echo "No Caddy error log"
} > logs/caddy-logs.txt 2>&1
echo -e "${GREEN}✓${NC} Caddy logs collected"

echo -e "${YELLOW}[6/10] Collecting Backend Configuration...${NC}"
{
    echo "=== Backend .env File ==="
    if [ -f /opt/ciso-assistant/backend/.env ]; then
        cat /opt/ciso-assistant/backend/.env | grep -v "SECRET\|PASSWORD\|KEY" || cat /opt/ciso-assistant/backend/.env
    else
        echo "Backend .env not found"
    fi
    echo ""
    echo "=== Backend Service File ==="
    [ -f /etc/systemd/system/ciso-backend.service ] && cat /etc/systemd/system/ciso-backend.service || echo "Service file not found"
} > configs/backend-config.txt 2>&1
echo -e "${GREEN}✓${NC} Backend config collected"

echo -e "${YELLOW}[7/10] Collecting Frontend Configuration...${NC}"
{
    echo "=== Frontend Service File ==="
    [ -f /etc/systemd/system/ciso-frontend-node.service ] && cat /etc/systemd/system/ciso-frontend-node.service || echo "Service file not found"
    echo ""
    echo "=== Frontend .env (if exists) ==="
    [ -f /opt/ciso-assistant/frontend/.env ] && cat /opt/ciso-assistant/frontend/.env || echo "No frontend .env"
    echo ""
    echo "=== Frontend hooks.server.ts ==="
    [ -f /opt/ciso-assistant/frontend/src/hooks.server.ts ] && cat /opt/ciso-assistant/frontend/src/hooks.server.ts || echo "hooks.server.ts not found"
} > configs/frontend-config.txt 2>&1
echo -e "${GREEN}✓${NC} Frontend config collected"

echo -e "${YELLOW}[8/10] Collecting Caddy Configuration...${NC}"
{
    echo "=== Caddyfile ==="
    [ -f /etc/caddy/Caddyfile ] && cat /etc/caddy/Caddyfile || echo "Caddyfile not found"
} > configs/caddy-config.txt 2>&1
echo -e "${GREEN}✓${NC} Caddy config collected"

echo -e "${YELLOW}[9/10] Testing API Endpoints...${NC}"
{
    echo "=== Testing Backend Health ==="
    echo "Backend API Build Endpoint:"
    curl -sS -w "\nHTTP Status: %{http_code}\n" http://localhost:8000/api/build 2>&1 || echo "FAILED"
    echo ""
    
    echo "=== Testing CSRF Endpoint ==="
    curl -sS -w "\nHTTP Status: %{http_code}\n" http://localhost:8000/api/csrf/ 2>&1 || echo "FAILED"
    echo ""
    
    echo "=== Testing Frontend (via Caddy) ==="
    curl -sS -I http://localhost/ 2>&1 || echo "FAILED"
    echo ""
    
    echo "=== Testing Login Endpoint ==="
    curl -sS -I http://localhost/login 2>&1 || echo "FAILED"
    echo ""
    
    echo "=== Testing API via Caddy ==="
    curl -sS -w "\nHTTP Status: %{http_code}\n" http://localhost/api/csrf/ 2>&1 || echo "FAILED"
    echo ""
    
    echo "=== Testing Auth Session Endpoint ==="
    curl -sS -X GET http://localhost:8000/api/_allauth/app/v1/auth/session 2>&1 || echo "FAILED"
    echo ""
    
    echo "=== Following Redirects from Root ==="
    curl -sS -L -I http://localhost/ 2>&1 | head -50 || echo "FAILED"
    
} > tests/api-tests.txt 2>&1
echo -e "${GREEN}✓${NC} API tests completed"

echo -e "${YELLOW}[10/10] Checking for Recent Changes...${NC}"
{
    echo "=== Recent Backend .env Backups ==="
    ls -lht /opt/ciso-assistant/backend/.env.backup* 2>/dev/null | head -10 || echo "No backups found"
    echo ""
    echo "=== Recent Frontend Service Backups ==="
    ls -lht /etc/systemd/system/ciso-frontend-node.service.backup* 2>/dev/null | head -10 || echo "No backups found"
    echo ""
    echo "=== Last Modified Files in Backend ==="
    find /opt/ciso-assistant/backend -type f -mtime -1 2>/dev/null | head -20 || echo "None"
    echo ""
    echo "=== Last Modified Files in Frontend ==="
    find /opt/ciso-assistant/frontend -type f -mtime -1 2>/dev/null | head -20 || echo "None"
} > configs/recent-changes.txt 2>&1
echo -e "${GREEN}✓${NC} Recent changes collected"

# Create summary
{
    echo "==================================="
    echo "CISO ASSISTANT DIAGNOSTIC SUMMARY"
    echo "==================================="
    echo "Timestamp: $(date)"
    echo "Diagnostic Directory: $DIAG_DIR"
    echo ""
    echo "SERVICES STATUS:"
    systemctl is-active ciso-backend && echo "  ✓ Backend: RUNNING" || echo "  ✗ Backend: STOPPED"
    systemctl is-active ciso-frontend-node && echo "  ✓ Frontend: RUNNING" || echo "  ✗ Frontend: STOPPED"
    systemctl is-active caddy && echo "  ✓ Caddy: RUNNING" || echo "  ✗ Caddy: STOPPED"
    echo ""
    echo "FILES COLLECTED:"
    echo "  - System info"
    echo "  - Service status"
    echo "  - Backend logs (200 lines)"
    echo "  - Frontend logs (200 lines)"
    echo "  - Caddy logs (200 lines)"
    echo "  - Backend configuration (.env, service file)"
    echo "  - Frontend configuration (service file, .env)"
    echo "  - Caddy configuration (Caddyfile)"
    echo "  - API endpoint tests"
    echo "  - Recent changes"
    echo ""
} > SUMMARY.txt

# Create tarball
cd /tmp
tar -czf "ciso-diagnostic-$TIMESTAMP.tar.gz" "ciso-diagnostic-$TIMESTAMP/"

echo -e "\n${GREEN}=========================================${NC}"
echo -e "${GREEN}✅ Diagnostic Collection Complete!${NC}"
echo -e "${GREEN}=========================================${NC}"
echo ""
echo -e "${BLUE}Diagnostic package created:${NC}"
echo -e "  ${GREEN}/tmp/ciso-diagnostic-$TIMESTAMP.tar.gz${NC}"
echo ""
echo -e "${BLUE}To download this file:${NC}"
echo -e "  ${YELLOW}scp -i your-key.pem ec2-user@YOUR_IP:/tmp/ciso-diagnostic-$TIMESTAMP.tar.gz .${NC}"
echo ""
echo -e "${BLUE}Or copy the contents:${NC}"
echo -e "  ${YELLOW}cat /tmp/ciso-diagnostic-$TIMESTAMP/SUMMARY.txt${NC}"
echo -e "  ${YELLOW}cat /tmp/ciso-diagnostic-$TIMESTAMP/logs/*.txt${NC}"
echo -e "  ${YELLOW}cat /tmp/ciso-diagnostic-$TIMESTAMP/configs/*.txt${NC}"
echo -e "  ${YELLOW}cat /tmp/ciso-diagnostic-$TIMESTAMP/tests/*.txt${NC}"
echo ""
echo -e "${GREEN}Done!${NC}"
