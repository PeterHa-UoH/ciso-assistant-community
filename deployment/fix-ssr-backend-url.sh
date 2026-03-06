#!/bin/bash
###############################################################################
# Fix Frontend SSR Backend URL
###############################################################################

set -e

echo "=========================================="
echo "Fix Frontend SSR Backend URL"
echo "=========================================="

# Update service file
SERVICE_FILE="/etc/systemd/system/ciso-frontend-node.service"
cp "$SERVICE_FILE" "${SERVICE_FILE}.backup-$(date +%Y%m%d-%H%M%S)"

# Set environment variable
sed -i 's|Environment=PORT=3030|Environment="PORT=3030" "PUBLIC_BACKEND_API_URL=/api"|' "$SERVICE_FILE"

echo "✓ Service file updated"
cat "$SERVICE_FILE"

# Reload and restart
systemctl daemon-reload
systemctl restart ciso-frontend-node

echo ""
echo "✅ DONE! Now:"
echo "  1. Clear browser cookies"
echo "  2. Try login again"
