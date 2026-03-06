#!/bin/bash
###############################################################################
# Show Critical Information for Redirect Loop Debug
# Run this and paste output here
###############################################################################

echo "========================================="
echo "CRITICAL SYSTEM INFORMATION"
echo "========================================="
echo ""

echo "=== EC2 IPs ==="
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null || echo "")
if [ -n "$TOKEN" ]; then
    PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)
    PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)
    echo "Public IP: $PUBLIC_IP"
    echo "Private IP: $PRIVATE_IP"
fi
echo ""

echo "=== SERVICES STATUS ==="
systemctl is-active ciso-backend && echo "Backend: RUNNING" || echo "Backend: STOPPED"
systemctl is-active ciso-frontend-node && echo "Frontend: RUNNING" || echo "Frontend: STOPPED"
systemctl is-active caddy && echo "Caddy: RUNNING" || echo "Caddy: STOPPED"
echo ""

echo "=== BACKEND .ENV (Critical Settings) ==="
if [ -f /opt/ciso-assistant/backend/.env ]; then
    grep -E "^CISO_ASSISTANT_URL=|^ALLOWED_HOSTS=|^CSRF_COOKIE_SECURE=|^SESSION_COOKIE_SECURE=|^DJANGO_SETTINGS_MODULE=" /opt/ciso-assistant/backend/.env || echo "Not found"
else
    echo "BACKEND .ENV NOT FOUND!"
fi
echo ""

echo "=== FRONTEND SERVICE ENVIRONMENT ==="
if [ -f /etc/systemd/system/ciso-frontend-node.service ]; then
    grep "Environment=" /etc/systemd/system/ciso-frontend-node.service || echo "Not found"
else
    echo "FRONTEND SERVICE FILE NOT FOUND!"
fi
echo ""

echo "=== CADDYFILE ==="
if [ -f /etc/caddy/Caddyfile ]; then
    cat /etc/caddy/Caddyfile
else
    echo "CADDYFILE NOT FOUND!"
fi
echo ""

echo "=== BACKEND LOGS (Last 30 lines) ==="
sudo journalctl -u ciso-backend -n 30 --no-pager 2>/dev/null || echo "Cannot read logs"
echo ""

echo "=== FRONTEND LOGS (Last 30 lines) ==="
sudo journalctl -u ciso-frontend-node -n 30 --no-pager 2>/dev/null || echo "Cannot read logs"
echo ""

echo "=== CADDY LOGS (Last 20 lines) ==="
sudo journalctl -u caddy -n 20 --no-pager 2>/dev/null || echo "Cannot read logs"
echo ""

echo "=== API ENDPOINT TESTS ==="
echo "Testing http://localhost/api/csrf/"
curl -sS -v http://localhost/api/csrf/ 2>&1 | head -30
echo ""

echo "Testing http://localhost/ (following redirects)"
curl -sS -I -L http://localhost/ 2>&1 | head -30
echo ""

echo "========================================="
echo "END OF CRITICAL INFO"
echo "========================================="
