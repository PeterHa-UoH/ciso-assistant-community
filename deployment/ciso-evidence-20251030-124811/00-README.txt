CISO Assistant Evidence Collection
===================================
Date: Thu Oct 30 12:48:15 UTC 2025
Public IP: 13.251.14.119
Public DNS: ec2-13-251-14-119.ap-southeast-1.compute.amazonaws.com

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
