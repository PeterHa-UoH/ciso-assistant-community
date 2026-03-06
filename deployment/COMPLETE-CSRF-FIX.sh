#!/bin/bash
#
# Complete Fix for CSRF Cookie Secure Flag Issue
# This script fixes HTTP cookie issues for non-HTTPS access
#

set -euo pipefail

BACKEND_DIR="/opt/ciso-assistant/ciso-assistant-community/backend"
SETTINGS_FILE="${BACKEND_DIR}/ciso_assistant/settings.py"
ENV_FILE="${BACKEND_DIR}/.env"

echo "========================================="
echo "  Complete CSRF Cookie Fix for HTTP"
echo "========================================="

# Step 1: Add .env loading to settings.py
echo "[1/5] Ensuring settings.py loads .env file..."

if ! grep -q "load_dotenv(BASE_DIR / \".env\")" "${SETTINGS_FILE}"; then
    # Backup first
    cp "${SETTINGS_FILE}" "${SETTINGS_FILE}.backup-$(date +%Y%m%d-%H%M%S)"
    
    # Find the line with load_dotenv and add another load_dotenv after it
    sed -i '/load_dotenv(BASE_DIR \/ ".meta")/a load_dotenv(BASE_DIR / ".env")  # Load environment variables' "${SETTINGS_FILE}"
    echo "✓ Added .env loading to settings.py"
else
    echo "✓ .env loading already present"
fi

# Step 2: Add cookie security settings to settings.py
echo "[2/5] Adding cookie security settings to settings.py..."

if ! grep -q "CSRF_COOKIE_SECURE = os.environ.get" "${SETTINGS_FILE}"; then
    cat >> "${SETTINGS_FILE}" << 'EOF'

# Cookie Security Settings (read from environment)
# These must be set to False for HTTP access (non-HTTPS)
CSRF_COOKIE_SECURE = os.environ.get("CSRF_COOKIE_SECURE", "False") == "True"
SESSION_COOKIE_SECURE = os.environ.get("SESSION_COOKIE_SECURE", "False") == "True"
SECURE_SSL_REDIRECT = os.environ.get("SECURE_SSL_REDIRECT", "False") == "True"
CSRF_COOKIE_SAMESITE = os.environ.get("CSRF_COOKIE_SAMESITE", "Lax")
SESSION_COOKIE_SAMESITE = os.environ.get("SESSION_COOKIE_SAMESITE", "Lax")

# Log cookie security settings
logger.info("Cookie Security Settings:")
logger.info(f"  CSRF_COOKIE_SECURE: {CSRF_COOKIE_SECURE}")
logger.info(f"  SESSION_COOKIE_SECURE: {SESSION_COOKIE_SECURE}")
logger.info(f"  SECURE_SSL_REDIRECT: {SECURE_SSL_REDIRECT}")
EOF
    echo "✓ Cookie settings added"
else
    echo "✓ Cookie settings already present"
fi

# Step 3: Ensure .env has correct settings
echo "[3/5] Updating .env file with HTTP-safe cookie settings..."

if [[ -f "${ENV_FILE}" ]]; then
    # Remove old settings
    sed -i '/^CSRF_COOKIE_SECURE=/d' "${ENV_FILE}"
    sed -i '/^SESSION_COOKIE_SECURE=/d' "${ENV_FILE}"
    sed -i '/^SECURE_SSL_REDIRECT=/d' "${ENV_FILE}"
    sed -i '/^CSRF_COOKIE_SAMESITE=/d' "${ENV_FILE}"
    sed -i '/^SESSION_COOKIE_SAMESITE=/d' "${ENV_FILE}"
    
    # Add new settings
    cat >> "${ENV_FILE}" << 'EOF'

# Cookie Security Settings - HTTP Mode (for non-HTTPS access)
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False
SECURE_SSL_REDIRECT=False
CSRF_COOKIE_SAMESITE=Lax
SESSION_COOKIE_SAMESITE=Lax
EOF
    echo "✓ .env updated"
else
    echo "✗ .env file not found!"
    exit 1
fi

# Step 4: Fix ownership
echo "[4/5] Fixing file ownership..."
chown cisoapp:cisoapp "${SETTINGS_FILE}"
chown cisoapp:cisoapp "${ENV_FILE}"
echo "✓ Ownership fixed"

# Step 5: Restart backend service
echo "[5/5] Restarting backend service..."
systemctl restart ciso-assistant-backend
sleep 5

if systemctl is-active --quiet ciso-assistant-backend; then
    echo "✓ Backend service restarted successfully"
else
    echo "✗ Backend service failed to start!"
    echo "Check logs: journalctl -u ciso-assistant-backend -n 50"
    exit 1
fi

echo ""
echo "========================================="
echo "✅ CSRF COOKIE FIX COMPLETE!"
echo "========================================="
echo ""
echo "Changes made:"
echo "  1. settings.py now loads .env file"
echo "  2. Cookie security settings added to settings.py"
echo "  3. .env configured for HTTP (non-HTTPS)"
echo "  4. Backend service restarted"
echo ""
echo "Test the application:"
echo "  curl -I http://localhost:8000/api/"
echo "  Open browser: http://13.251.15.11"
echo ""
echo "Login credentials:"
echo "  Email: admin@ciso-assistant.local"
echo "  Password: ChangeMe123!"
echo ""
echo "⚠️  Note: These settings allow cookies over HTTP."
echo "    For production with HTTPS, set these to True:"
echo "      CSRF_COOKIE_SECURE=True"
echo "      SESSION_COOKIE_SECURE=True"
echo ""
