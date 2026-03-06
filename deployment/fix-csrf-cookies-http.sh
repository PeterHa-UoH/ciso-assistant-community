#!/bin/bash
#
# Quick Fix for CSRF Cookie Secure Flag on HTTP
# Run this on EC2 to allow cookies over HTTP (non-HTTPS)
#

set -euo pipefail

BACKEND_DIR="/opt/ciso-assistant/ciso-assistant-community/backend"
ENV_FILE="${BACKEND_DIR}/.env"

echo "========================================="
echo "  Fixing CSRF Cookie Settings for HTTP"
echo "========================================="

# Check if .env exists
if [[ ! -f "${ENV_FILE}" ]]; then
    echo "ERROR: .env file not found at ${ENV_FILE}"
    exit 1
fi

echo "[1/4] Backing up current .env file..."
cp "${ENV_FILE}" "${ENV_FILE}.backup-$(date +%Y%m%d-%H%M%S)"
echo "✓ Backup created"

echo "[2/4] Updating security settings for HTTP..."

# Remove existing security settings if present
sed -i '/^CSRF_COOKIE_SECURE=/d' "${ENV_FILE}"
sed -i '/^SESSION_COOKIE_SECURE=/d' "${ENV_FILE}"
sed -i '/^SECURE_SSL_REDIRECT=/d' "${ENV_FILE}"
sed -i '/^CSRF_COOKIE_SAMESITE=/d' "${ENV_FILE}"
sed -i '/^SESSION_COOKIE_SAMESITE=/d' "${ENV_FILE}"

# Add HTTP-friendly security settings
cat >> "${ENV_FILE}" << 'EOF'

# Security Settings - HTTP Mode (for non-HTTPS access)
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False
SECURE_SSL_REDIRECT=False
CSRF_COOKIE_SAMESITE=Lax
SESSION_COOKIE_SAMESITE=Lax
EOF

echo "✓ Settings updated"

echo "[3/4] Restarting backend service..."
systemctl restart ciso-assistant-backend
sleep 3
echo "✓ Service restarted"

echo "[4/4] Checking service status..."
if systemctl is-active --quiet ciso-assistant-backend; then
    echo "✓ Service is running"
else
    echo "✗ Service failed to start"
    echo "Check logs: journalctl -u ciso-assistant-backend -n 50"
    exit 1
fi

echo ""
echo "========================================="
echo "✅ CSRF Cookie Fix Applied!"
echo "========================================="
echo ""
echo "Try logging in again at: http://13.251.15.11"
echo ""
echo "Note: These settings allow HTTP cookies."
echo "For production, you should:"
echo "1. Set up HTTPS with a proper SSL certificate"
echo "2. Change these settings back to True"
echo ""
