#!/bin/bash
###############################################################################
# CISO Assistant - Diagnose CSRF Issue
###############################################################################

set -e

echo "=========================================="
echo "CISO Assistant - CSRF Diagnostics"
echo "=========================================="
echo ""

# Get current metadata
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname)

echo "Current EC2 Info:"
echo "  Public IP:  $PUBLIC_IP"
echo "  Public DNS: $PUBLIC_DNS"
echo ""

echo "Backend .env Configuration:"
echo "-------------------------------------------"
grep -E "^ALLOWED_HOSTS=|^CSRF_TRUSTED_ORIGINS=|^CISO_ASSISTANT_URL=|^DEBUG=|^CSRF_COOKIE_SECURE=|^SESSION_COOKIE_SECURE=" /opt/ciso-assistant/backend/.env
echo ""

echo "Backend Service Status:"
echo "-------------------------------------------"
systemctl status ciso-backend --no-pager -l | head -20
echo ""

echo "Recent Backend Logs (last 20 lines):"
echo "-------------------------------------------"
journalctl -u ciso-backend -n 20 --no-pager
echo ""

echo "Test CSRF Endpoint:"
echo "-------------------------------------------"
curl -si http://localhost/api/csrf/ | head -20
echo ""

echo "Test Login from localhost:"
echo "-------------------------------------------"
CSRF_RESPONSE=$(curl -sS http://localhost/api/csrf/)
CSRF_TOKEN=$(echo $CSRF_RESPONSE | python3 -c 'import sys,json; print(json.load(sys.stdin)["csrfToken"])' 2>/dev/null || echo "FAILED")

if [ "$CSRF_TOKEN" != "FAILED" ]; then
    echo "CSRF Token obtained: ${CSRF_TOKEN:0:20}..."
    
    LOGIN_RESPONSE=$(curl -si -X POST http://localhost/api/_allauth/app/v1/auth/login \
        -H "Content-Type: application/json" \
        -H "X-CSRFToken: $CSRF_TOKEN" \
        -d '{"email":"admin3@example.com","password":"123456"}' 2>&1)
    
    echo "$LOGIN_RESPONSE" | head -30
else
    echo "Failed to get CSRF token"
fi
echo ""

echo "Django Settings Check:"
echo "-------------------------------------------"
cd /opt/ciso-assistant/backend
sudo -u cisoapp bash -c 'source $(poetry env info --path)/bin/activate && python manage.py shell << EOF
from django.conf import settings
print(f"DEBUG: {settings.DEBUG}")
print(f"ALLOWED_HOSTS: {settings.ALLOWED_HOSTS}")
print(f"CSRF_TRUSTED_ORIGINS: {settings.CSRF_TRUSTED_ORIGINS}")
print(f"CSRF_COOKIE_SECURE: {settings.CSRF_COOKIE_SECURE}")
print(f"SESSION_COOKIE_SECURE: {settings.SESSION_COOKIE_SECURE}")
EOF'
echo ""

echo "=========================================="
echo "Diagnostics Complete"
echo "=========================================="
