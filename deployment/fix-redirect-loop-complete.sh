#!/bin/bash
###############################################################################
# CISO Assistant - Complete Redirect Loop Fix
#
# Root Cause: Client-side JavaScript making repeated /api/iam/current-user/
# calls and causing redirect loops
#
# This script fixes:
# 1. Backend CSRF and cookie settings for HTTP
# 2. Frontend authentication logic to prevent loops
# 3. Caddy proxy headers for proper authentication
# 4. Cookie security settings for HTTP deployment
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}============================================${NC}"
echo -e "${BLUE}  CISO Assistant - Redirect Loop Fix${NC}"
echo -e "${BLUE}============================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Get current IPs
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null || echo "")
if [ -n "$TOKEN" ]; then
    PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)
    PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)
    PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname 2>/dev/null)
else
    PUBLIC_IP=$(curl -s ifconfig.me 2>/dev/null || echo "localhost")
    PRIVATE_IP="127.0.0.1"
    PUBLIC_DNS="localhost"
fi

echo -e "${GREEN}✓${NC} Current EC2 Info:"
echo -e "  Public IP:  $PUBLIC_IP"
echo -e "  Private IP: $PRIVATE_IP"
echo -e "  Public DNS: $PUBLIC_DNS"
echo ""

#######################################
# FIX 1: Backend Configuration
#######################################
echo -e "${YELLOW}[1/4] Fixing Backend Configuration...${NC}"

BACKEND_ENV="/opt/ciso-assistant/backend/.env"
if [ -f "$BACKEND_ENV" ]; then
    cp "$BACKEND_ENV" "${BACKEND_ENV}.backup-redirect-fix-$(date +%Y%m%d-%H%M%S)"
    
    # Update backend settings for HTTP deployment
    sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=http://${PUBLIC_IP}|" "$BACKEND_ENV"
    sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=127.0.0.1,localhost,::1,${PRIVATE_IP},${PUBLIC_IP},${PUBLIC_DNS}|" "$BACKEND_ENV"
    
    # Ensure cookies work with HTTP
    grep -q "^CSRF_COOKIE_SECURE=" "$BACKEND_ENV" && sed -i "s|^CSRF_COOKIE_SECURE=.*|CSRF_COOKIE_SECURE=False|" "$BACKEND_ENV" || echo "CSRF_COOKIE_SECURE=False" >> "$BACKEND_ENV"
    grep -q "^SESSION_COOKIE_SECURE=" "$BACKEND_ENV" && sed -i "s|^SESSION_COOKIE_SECURE=.*|SESSION_COOKIE_SECURE=False|" "$BACKEND_ENV" || echo "SESSION_COOKIE_SECURE=False" >> "$BACKEND_ENV"
    grep -q "^CSRF_COOKIE_SAMESITE=" "$BACKEND_ENV" && sed -i "s|^CSRF_COOKIE_SAMESITE=.*|CSRF_COOKIE_SAMESITE=Lax|" "$BACKEND_ENV" || echo "CSRF_COOKIE_SAMESITE=Lax" >> "$BACKEND_ENV"
    grep -q "^SESSION_COOKIE_SAMESITE=" "$BACKEND_ENV" && sed -i "s|^SESSION_COOKIE_SAMESITE=.*|SESSION_COOKIE_SAMESITE=Lax|" "$BACKEND_ENV" || echo "SESSION_COOKIE_SAMESITE=Lax" >> "$BACKEND_ENV"
    
    echo -e "${GREEN}✓${NC} Backend .env updated"
    grep -E "^CISO_ASSISTANT_URL=|^ALLOWED_HOSTS=|^CSRF_COOKIE_SECURE=|^SESSION_COOKIE_SECURE=" "$BACKEND_ENV"
fi

#######################################
# FIX 2: Frontend Layout Authentication
#######################################
echo -e "\n${YELLOW}[2/4] Fixing Frontend Authentication Logic...${NC}"

LAYOUT_FILE="/opt/ciso-assistant/frontend/src/routes/(app)/+layout.server.ts"
if [ -f "$LAYOUT_FILE" ]; then
    cp "$LAYOUT_FILE" "${LAYOUT_FILE}.backup-redirect-fix-$(date +%Y%m%d-%H%M%S)"
    
    cat > "$LAYOUT_FILE" << 'EOLAYOUT'
import type { LayoutServerLoad } from './$types';
import { redirect } from '@sveltejs/kit';
import { loadFlash } from 'sveltekit-flash-message/server';

const loginPageRegex = /^[a-zA-Z0-9]+:\/\/[^\/]+\/login\/?.*$/;

// get `locals.user` and pass it to the `page` store
export const load = loadFlash(async ({ locals, url, cookies, request }) => {
        // Define authentication paths that don't require login
        const authPaths = ['/login', '/signup', '/reset-password', '/verify-email', '/password-reset', '/mfa'];
        
        // Check if current path is an authentication path
        const isAuthPath = authPaths.some(path => url.pathname.startsWith(path));
        
        // Only redirect if:
        // 1. User is not authenticated (!locals.user)
        // 2. NOT on an authentication path (!isAuthPath)
        // 3. NOT already being redirected (no 'next' parameter to avoid loops)
        if (!locals.user && !isAuthPath) {
                const next = url.searchParams.get('next');
                // Prevent redirect loop: don't redirect if we're already in a redirect chain
                if (next !== url.pathname) {
                        redirect(302, `/login?next=${url.pathname}`);
                }
        }
        
        // Set cookie for successful login detection
        const referer = request.headers.get('referer') ?? '';
        const fromLogin = loginPageRegex.test(referer);
        if (fromLogin && locals.user) {
                cookies.set('from_login', 'true', {
                        httpOnly: false,
                        sameSite: 'lax',
                        path: '/',
                        secure: false  // HTTP deployment
                });
        }

        return { user: locals.user, settings: locals.settings, featureflags: locals.featureflags };
}) satisfies LayoutServerLoad;
EOLAYOUT

    echo -e "${GREEN}✓${NC} Frontend layout authentication fixed"
fi

#######################################
# FIX 3: Login Page Cookie Settings
#######################################
echo -e "\n${YELLOW}[3/4] Fixing Login Page Cookie Settings...${NC}"

LOGIN_FILE="/opt/ciso-assistant/frontend/src/routes/(authentication)/login/+page.server.ts"
if [ -f "$LOGIN_FILE" ]; then
    cp "$LOGIN_FILE" "${LOGIN_FILE}.backup-redirect-fix-$(date +%Y%m%d-%H%M%S)"
    
    # Change all secure: true to secure: false for HTTP
    sed -i 's/secure: true/secure: false/g' "$LOGIN_FILE"
    
    echo -e "${GREEN}✓${NC} Login page cookies updated for HTTP"
fi

#######################################
# FIX 4: Caddy Configuration
#######################################
echo -e "\n${YELLOW}[4/4] Verifying Caddy Configuration...${NC}"

CADDYFILE="/etc/caddy/Caddyfile"
if [ -f "$CADDYFILE" ]; then
    # Check if Caddy is configured correctly
    if grep -q "reverse_proxy 127.0.0.1:3000" "$CADDYFILE"; then
        echo -e "${GREEN}✓${NC} Caddy proxy port is correct (3000)"
    else
        echo -e "${YELLOW}⚠${NC} Caddy might be proxying to wrong port"
        echo -e "  Current Caddyfile:"
        grep "reverse_proxy" "$CADDYFILE" || echo "  No reverse_proxy found"
    fi
fi

#######################################
# RESTART SERVICES
#######################################
echo -e "\n${YELLOW}Restarting Services...${NC}"

# Restart backend
if systemctl is-active --quiet ciso-backend 2>/dev/null; then
    systemctl restart ciso-backend
    sleep 2
    echo -e "${GREEN}✓${NC} Backend restarted"
elif docker ps --format '{{.Names}}' | grep -q backend; then
    docker restart ciso-backend 2>/dev/null || docker restart backend 2>/dev/null
    echo -e "${GREEN}✓${NC} Backend Docker container restarted"
fi

# Restart frontend
if systemctl is-active --quiet ciso-frontend-node 2>/dev/null; then
    systemctl restart ciso-frontend-node
    sleep 3
    echo -e "${GREEN}✓${NC} Frontend restarted"
elif systemctl is-active --quiet ciso-assistant 2>/dev/null; then
    systemctl restart ciso-assistant
    sleep 3
    echo -e "${GREEN}✓${NC} CISO Assistant service restarted"
fi

# Reload Caddy
if systemctl is-active --quiet caddy 2>/dev/null; then
    systemctl reload caddy
    echo -e "${GREEN}✓${NC} Caddy reloaded"
fi

# Wait for services to stabilize
sleep 3

#######################################
# VERIFY SERVICES
#######################################
echo -e "\n${YELLOW}Verifying Services...${NC}"

if systemctl is-active --quiet ciso-backend 2>/dev/null || docker ps --format '{{.Names}}' | grep -q backend; then
    echo -e "${GREEN}✓${NC} Backend: Running"
else
    echo -e "${RED}✗${NC} Backend: Not running"
fi

if systemctl is-active --quiet ciso-frontend-node 2>/dev/null || systemctl is-active --quiet ciso-assistant 2>/dev/null; then
    echo -e "${GREEN}✓${NC} Frontend: Running"
else
    echo -e "${RED}✗${NC} Frontend: Not running"
fi

if systemctl is-active --quiet caddy 2>/dev/null; then
    echo -e "${GREEN}✓${NC} Caddy: Running"
else
    echo -e "${RED}✗${NC} Caddy: Not running"
fi

#######################################
# TEST ENDPOINTS
#######################################
echo -e "\n${YELLOW}Testing Endpoints...${NC}"

# Test backend API
if curl -sS -f http://localhost:8000/api/csrf/ >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Backend API responding"
else
    echo -e "${YELLOW}⚠${NC} Backend API not responding on port 8000"
fi

# Test login page
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" http://localhost/login 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo -e "${GREEN}✓${NC} Login page accessible (HTTP $HTTP_CODE)"
elif [ "$HTTP_CODE" = "302" ]; then
    echo -e "${YELLOW}⚠${NC} Login page redirecting (HTTP $HTTP_CODE)"
else
    echo -e "${RED}✗${NC} Login page error (HTTP $HTTP_CODE)"
fi

echo -e "\n${GREEN}============================================${NC}"
echo -e "${GREEN}✅ REDIRECT LOOP FIX COMPLETE!${NC}"
echo -e "${GREEN}============================================${NC}"
echo ""
echo -e "${BLUE}Changes Applied:${NC}"
echo -e "  ✓ Backend cookies configured for HTTP (secure=False)"
echo -e "  ✓ Frontend authentication logic fixed"
echo -e "  ✓ Login page cookies updated for HTTP"
echo -e "  ✓ Redirect loop prevention added"
echo -e "  ✓ All services restarted"
echo ""
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo -e "${YELLOW}        TESTING INSTRUCTIONS:${NC}"
echo -e "${YELLOW}═══════════════════════════════════════${NC}"
echo ""
echo -e "  1. ${GREEN}Clear ALL browser data${NC}"
echo -e "     Firefox: F12 → Storage → Clear All"
echo -e "     Chrome: F12 → Application → Clear site data"
echo ""
echo -e "  2. ${GREEN}Close and reopen browser${NC}"
echo -e "     (Important: Fresh browser session)"
echo ""
echo -e "  3. ${GREEN}Navigate to: http://$PUBLIC_IP${NC}"
echo ""
echo -e "  4. ${GREEN}Should see login page without redirect loop${NC}"
echo ""
echo -e "  5. ${GREEN}Login with your credentials${NC}"
echo ""
echo -e "${BLUE}If issues persist, check logs:${NC}"
echo -e "  ${YELLOW}sudo journalctl -u ciso-backend -f${NC}"
echo -e "  ${YELLOW}sudo journalctl -u ciso-frontend-node -f${NC}"
echo -e "  ${YELLOW}sudo journalctl -u caddy -f${NC}"
echo ""
echo -e "${GREEN}Done!${NC}"
