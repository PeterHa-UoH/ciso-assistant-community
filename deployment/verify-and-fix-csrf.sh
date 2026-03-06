#!/bin/bash
###############################################################################
# Verify and Fix CSRF Cookie Issue
###############################################################################

set -e

echo "=========================================="
echo "Verify Current Configuration"
echo "=========================================="
echo ""

cd /opt/ciso-assistant/frontend

echo "1. Checking hooks.server.ts CSRF cookie setting:"
echo "-------------------------------------------"
grep -A6 "event.cookies.set('csrftoken'" src/hooks.server.ts || echo "NOT FOUND"
echo ""

echo "2. Checking login page cookie settings:"
echo "-------------------------------------------"
grep -A5 "cookies.set('token'" src/routes/\(authentication\)/login/+page.server.ts | head -20
echo ""

echo "3. Current backend .env CSRF settings:"
echo "-------------------------------------------"
grep -E "ALLOWED_HOSTS|CSRF_TRUSTED_ORIGINS|CSRF_COOKIE_SECURE|SESSION_COOKIE_SECURE" /opt/ciso-assistant/backend/.env
echo ""

echo "4. Testing from browser perspective (what you're seeing):"
echo "-------------------------------------------"
# Get current public IP
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)

echo "Testing CSRF endpoint from public IP perspective..."
CSRF_RESPONSE=$(curl -sS -i "http://${PUBLIC_IP}/api/csrf/" 2>&1)
echo "$CSRF_RESPONSE" | grep -E "HTTP|Set-Cookie|csrftoken" || echo "No CSRF cookie in response"
echo ""

echo "5. Testing login endpoint:"
echo "-------------------------------------------"
CSRF_TOKEN=$(curl -sS "http://${PUBLIC_IP}/api/csrf/" | python3 -c 'import sys,json; print(json.load(sys.stdin)["csrfToken"])' 2>/dev/null || echo "FAILED")

if [ "$CSRF_TOKEN" != "FAILED" ]; then
    echo "CSRF Token: ${CSRF_TOKEN:0:30}..."
    
    LOGIN_TEST=$(curl -sS -i -X POST "http://${PUBLIC_IP}/api/_allauth/app/v1/auth/login" \
        -H "Content-Type: application/json" \
        -H "Origin: http://${PUBLIC_IP}" \
        -H "Referer: http://${PUBLIC_IP}/login" \
        -d '{"email":"admin3@example.com","password":"123456"}' 2>&1)
    
    echo "$LOGIN_TEST" | head -30
fi

echo ""
echo "=========================================="
echo "Analysis Complete"
echo "=========================================="
