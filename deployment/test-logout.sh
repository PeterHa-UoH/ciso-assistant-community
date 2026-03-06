#!/bin/bash
###############################################################################
# Test Logout Endpoint
###############################################################################

set -e

echo "Testing logout endpoint..."
echo ""

# Test 1: Check if allauth session endpoint is accessible
echo "1. Testing allauth session endpoint..."
curl -X DELETE http://localhost:8000/api/_allauth/app/v1/auth/session -v 2>&1 | head -20

echo ""
echo "2. Testing from public IP..."
PUBLIC_IP=$(curl -sS http://169.254.169.254/latest/meta-data/public-ipv4)
curl -X DELETE http://$PUBLIC_IP/api/_allauth/app/v1/auth/session -v 2>&1 | head -20

echo ""
echo "Done!"
