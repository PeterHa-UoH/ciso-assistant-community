#!/bin/bash
echo "Verifying CISO Assistant installation..."

# Check if containers are running
if ! docker ps | grep -q "backend\|huey\|frontend\|caddy"; then
    echo "❌ Error: CISO Assistant containers are not running"
    exit 1
fi

# Check if application responds
if ! curl -f -s -k https://localhost:8443/ > /dev/null; then
    echo "❌ Error: CISO Assistant is not responding on port 8443"
    exit 1
fi

echo "✅ CISO Assistant is running successfully!"
echo "🌐 Access it at: https://localhost:8443"
