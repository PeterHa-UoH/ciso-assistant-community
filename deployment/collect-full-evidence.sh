#!/bin/bash
###############################################################################
# CISO Assistant - Complete Evidence Collection
###############################################################################

set -e

OUTPUT_DIR="/tmp/ciso-evidence-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUTPUT_DIR"

echo "=========================================="
echo "Collecting Complete Evidence"
echo "=========================================="
echo "Output directory: $OUTPUT_DIR"
echo ""

# 1. System Info
echo "[1/15] System information..."
cat > "$OUTPUT_DIR/01-system.txt" << EOF
Date: $(date)
Hostname: $(hostname)
Public IP: $(curl -sS -H "X-aws-ec2-metadata-token: $(curl -sS -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 21600')" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null || echo "N/A")
Public DNS: $(curl -sS -H "X-aws-ec2-metadata-token: $(curl -sS -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 21600')" http://169.254.169.254/latest/meta-data/public-hostname 2>/dev/null || echo "N/A")
Private IP: $(curl -sS -H "X-aws-ec2-metadata-token: $(curl -sS -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 21600')" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null || echo "N/A")
EOF

# 2. Service Status
echo "[2/15] Service status..."
systemctl status ciso-backend --no-pager -l > "$OUTPUT_DIR/02-backend-service.txt" 2>&1 || true
systemctl status ciso-frontend-node --no-pager -l > "$OUTPUT_DIR/02-frontend-service.txt" 2>&1 || true
systemctl status caddy --no-pager -l > "$OUTPUT_DIR/02-caddy-service.txt" 2>&1 || true

# 3. Service Files
echo "[3/15] Service configuration files..."
cat /etc/systemd/system/ciso-backend.service > "$OUTPUT_DIR/03-backend-service-file.txt" 2>&1 || true
cat /etc/systemd/system/ciso-frontend-node.service > "$OUTPUT_DIR/03-frontend-service-file.txt" 2>&1 || true
cat /etc/caddy/Caddyfile > "$OUTPUT_DIR/03-caddyfile.txt" 2>&1 || true

# 4. Backend Configuration
echo "[4/15] Backend configuration..."
cat /opt/ciso-assistant/backend/.env > "$OUTPUT_DIR/04-backend-env.txt" 2>&1 || echo "File not found" > "$OUTPUT_DIR/04-backend-env.txt"

# 5. Frontend Configuration
echo "[5/15] Frontend configuration..."
echo "=== Frontend Service Environment ===" > "$OUTPUT_DIR/05-frontend-config.txt"
grep "Environment=" /etc/systemd/system/ciso-frontend-node.service >> "$OUTPUT_DIR/05-frontend-config.txt" 2>&1 || echo "No Environment line" >> "$OUTPUT_DIR/05-frontend-config.txt"

echo "" >> "$OUTPUT_DIR/05-frontend-config.txt"
echo "=== Frontend Process Environment ===" >> "$OUTPUT_DIR/05-frontend-config.txt"
FRONTEND_PID=$(systemctl show -p MainPID --value ciso-frontend-node)
if [ "$FRONTEND_PID" != "0" ] && [ -n "$FRONTEND_PID" ]; then
    tr '\0' '\n' < /proc/$FRONTEND_PID/environ 2>/dev/null | grep -E "PUBLIC_|PORT|NODE" >> "$OUTPUT_DIR/05-frontend-config.txt" || echo "Could not read process env" >> "$OUTPUT_DIR/05-frontend-config.txt"
else
    echo "Frontend not running" >> "$OUTPUT_DIR/05-frontend-config.txt"
fi

echo "" >> "$OUTPUT_DIR/05-frontend-config.txt"
echo "=== hooks.server.ts CSRF Cookie ===" >> "$OUTPUT_DIR/05-frontend-config.txt"
grep -A7 "event.cookies.set('csrftoken'" /opt/ciso-assistant/frontend/src/hooks.server.ts >> "$OUTPUT_DIR/05-frontend-config.txt" 2>&1 || echo "Not found" >> "$OUTPUT_DIR/05-frontend-config.txt"

echo "" >> "$OUTPUT_DIR/05-frontend-config.txt"
echo "=== login page.server.ts Cookies ===" >> "$OUTPUT_DIR/05-frontend-config.txt"
grep -A6 "cookies.set('token'" /opt/ciso-assistant/frontend/src/routes/\(authentication\)/login/+page.server.ts 2>/dev/null | head -20 >> "$OUTPUT_DIR/05-frontend-config.txt" || echo "Not found" >> "$OUTPUT_DIR/05-frontend-config.txt"

echo "" >> "$OUTPUT_DIR/05-frontend-config.txt"
echo "=== constants.ts BASE_API_URL ===" >> "$OUTPUT_DIR/05-frontend-config.txt"
grep -A5 "BASE_API_URL" /opt/ciso-assistant/frontend/src/lib/utils/constants.ts >> "$OUTPUT_DIR/05-frontend-config.txt" 2>&1 || echo "Not found" >> "$OUTPUT_DIR/05-frontend-config.txt"

# 6. Recent Logs
echo "[6/15] Recent logs..."
journalctl -u ciso-backend -n 100 --no-pager > "$OUTPUT_DIR/06-backend-logs.txt" 2>&1 || true
journalctl -u ciso-frontend-node -n 100 --no-pager > "$OUTPUT_DIR/06-frontend-logs.txt" 2>&1 || true
journalctl -u caddy -n 50 --no-pager > "$OUTPUT_DIR/06-caddy-logs.txt" 2>&1 || true

# 7. Access Logs
echo "[7/15] Access logs..."
if [ -f /opt/ciso-assistant/logs/gunicorn-access.log ]; then
    tail -100 /opt/ciso-assistant/logs/gunicorn-access.log > "$OUTPUT_DIR/07-gunicorn-access.txt"
else
    echo "No access log found" > "$OUTPUT_DIR/07-gunicorn-access.txt"
fi

# 8. Test from localhost
echo "[8/15] Testing from localhost..."
{
    echo "=== CSRF Endpoint ==="
    curl -si http://localhost/api/csrf/ | head -30
    
    echo ""
    echo "=== Login Test (localhost) ==="
    curl -si -X POST http://localhost/api/_allauth/app/v1/auth/login \
        -H "Content-Type: application/json" \
        -H "Origin: http://localhost" \
        -d '{"email":"admin3@example.com","password":"123456"}' | head -50
} > "$OUTPUT_DIR/08-localhost-tests.txt" 2>&1

# 9. Test from public IP
echo "[9/15] Testing from public IP..."
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname)

{
    echo "Testing with IP: $PUBLIC_IP"
    echo "Testing with DNS: $PUBLIC_DNS"
    echo ""
    
    echo "=== CSRF Endpoint (Public IP) ==="
    curl -si "http://${PUBLIC_IP}/api/csrf/" | head -30
    
    echo ""
    echo "=== CSRF Endpoint (Public DNS) ==="
    curl -si "http://${PUBLIC_DNS}/api/csrf/" | head -30
    
    echo ""
    echo "=== Login Test (Public IP) ==="
    curl -si -X POST "http://${PUBLIC_IP}/api/_allauth/app/v1/auth/login" \
        -H "Content-Type: application/json" \
        -H "Origin: http://${PUBLIC_IP}" \
        -H "Referer: http://${PUBLIC_IP}/login" \
        -d '{"email":"admin3@example.com","password":"123456"}' | head -50
} > "$OUTPUT_DIR/09-public-tests.txt" 2>&1

# 10. Django Settings Check
echo "[10/15] Django settings check..."
{
    cd /opt/ciso-assistant/backend
    sudo -u cisoapp bash << 'DJANGO_CHECK'
source $(poetry env info --path 2>/dev/null || echo "/home/cisoapp/.cache/pypoetry/virtualenvs/ciso-assistant-community-"*)/bin/activate 2>/dev/null || true
python manage.py shell << 'EOF'
from django.conf import settings
print("=== Django Settings ===")
print(f"DEBUG: {settings.DEBUG}")
print(f"ALLOWED_HOSTS: {settings.ALLOWED_HOSTS}")
print(f"CSRF_TRUSTED_ORIGINS: {settings.CSRF_TRUSTED_ORIGINS}")
print(f"CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
print(f"SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")
print(f"CSRF_COOKIE_HTTPONLY: {settings.CSRF_COOKIE_HTTPONLY}")
print(f"CSRF_COOKIE_SAMESITE: {settings.CSRF_COOKIE_SAMESITE}")
EOF
DJANGO_CHECK
} > "$OUTPUT_DIR/10-django-settings.txt" 2>&1

# 11. Network and Ports
echo "[11/15] Network and ports..."
{
    echo "=== Listening Ports ==="
    netstat -tlnp | grep -E ":(80|3030|8000|5432) "
    
    echo ""
    echo "=== Processes ==="
    ps aux | grep -E "caddy|gunicorn|node.*build|postgres" | grep -v grep
} > "$OUTPUT_DIR/11-network-ports.txt" 2>&1

# 12. Frontend Build Info
echo "[12/15] Frontend build info..."
{
    echo "=== Build Directory ==="
    ls -lah /opt/ciso-assistant/frontend/build/ 2>&1 | head -20 || echo "Build dir not found"
    
    echo ""
    echo "=== Package.json ==="
    cat /opt/ciso-assistant/frontend/package.json 2>&1 | head -30 || echo "Not found"
} > "$OUTPUT_DIR/12-frontend-build.txt" 2>&1

# 13. Test Direct Backend Access
echo "[13/15] Testing direct backend access..."
{
    echo "=== Direct to Gunicorn (8000) ==="
    curl -si http://localhost:8000/api/csrf/ | head -20
    
    echo ""
    echo "=== Direct to Frontend Node (3030) ==="
    curl -si http://localhost:3030/ | head -20
} > "$OUTPUT_DIR/13-direct-access.txt" 2>&1

# 14. Browser Simulation Test
echo "[14/15] Browser simulation test..."
{
    echo "=== Simulating Browser Flow ==="
    
    # Step 1: Get CSRF token
    echo "1. Getting CSRF token..."
    CSRF_RESPONSE=$(curl -sS -i "http://${PUBLIC_IP}/api/csrf/")
    echo "$CSRF_RESPONSE" | head -30
    
    CSRF_TOKEN=$(echo "$CSRF_RESPONSE" | grep -oP '(?<="csrfToken":")[^"]+' | head -1)
    CSRF_COOKIE=$(echo "$CSRF_RESPONSE" | grep -i "set-cookie.*csrftoken" | sed 's/.*csrftoken=\([^;]*\).*/\1/')
    
    echo ""
    echo "CSRF Token: $CSRF_TOKEN"
    echo "CSRF Cookie: $CSRF_COOKIE"
    
    # Step 2: Attempt login with full headers
    echo ""
    echo "2. Attempting login with all headers..."
    curl -si -X POST "http://${PUBLIC_IP}/api/_allauth/app/v1/auth/login" \
        -H "Content-Type: application/json" \
        -H "Origin: http://${PUBLIC_IP}" \
        -H "Referer: http://${PUBLIC_IP}/login" \
        -H "X-CSRFToken: $CSRF_TOKEN" \
        -H "Cookie: csrftoken=$CSRF_COOKIE" \
        -d '{"email":"admin3@example.com","password":"123456"}' | head -50
        
} > "$OUTPUT_DIR/14-browser-simulation.txt" 2>&1

# 15. Summary
echo "[15/15] Creating summary..."
cat > "$OUTPUT_DIR/00-README.txt" << EOF
CISO Assistant Evidence Collection
===================================
Date: $(date)
Public IP: $PUBLIC_IP
Public DNS: $PUBLIC_DNS

Files in this collection:
-------------------------
01-system.txt - System information and IPs
02-*-service.txt - Service status for backend, frontend, caddy
03-*-service-file.txt - Systemd service files
03-caddyfile.txt - Caddy reverse proxy config
04-backend-env.txt - Backend .env configuration
05-frontend-config.txt - Frontend configuration (service, hooks, constants)
06-*-logs.txt - Recent service logs
07-gunicorn-access.txt - Backend access logs
08-localhost-tests.txt - API tests from localhost
09-public-tests.txt - API tests from public IP
10-django-settings.txt - Django runtime settings
11-network-ports.txt - Network ports and processes
12-frontend-build.txt - Frontend build information
13-direct-access.txt - Direct backend/frontend access tests
14-browser-simulation.txt - Full browser flow simulation
00-README.txt - This file

Key Things to Check:
-------------------
1. Check 05-frontend-config.txt for PUBLIC_BACKEND_API_URL setting
2. Check 04-backend-env.txt for CSRF_TRUSTED_ORIGINS
3. Check 10-django-settings.txt for actual Django CSRF settings
4. Check 14-browser-simulation.txt for the full login flow
5. Compare 08-localhost-tests.txt vs 09-public-tests.txt
6. Check 06-frontend-logs.txt for SSR errors
EOF

# Create tarball
echo ""
echo "Creating tarball..."
cd /tmp
tar -czf "${OUTPUT_DIR}.tar.gz" "$(basename $OUTPUT_DIR)"

echo ""
echo "=========================================="
echo "✓ Evidence Collection Complete"
echo "=========================================="
echo ""
echo "Evidence saved to:"
echo "  Directory: $OUTPUT_DIR"
echo "  Tarball:   ${OUTPUT_DIR}.tar.gz"
echo ""
echo "To download from EC2:"
echo "  scp ec2-user@YOUR-IP:${OUTPUT_DIR}.tar.gz ."
echo ""
echo "Or view files directly:"
echo "  ls -lh $OUTPUT_DIR/"
echo ""
