# 🚨 URGENT FIX - CSRF Error "Cross-site POST form submissions are forbidden"

## Problem
Login shows: **"Cross-site POST form submissions are forbidden"**

## Root Cause
Backend `.env` has old IP addresses in `ALLOWED_HOSTS` and `CSRF_TRUSTED_ORIGINS`

## ⚡ QUICK FIX - Copy This Into SSM

```bash
sudo bash << 'SCRIPT_END'
set -e
echo "🔧 Fixing Backend CSRF Configuration..."

# Get current EC2 metadata
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
PUBLIC_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-hostname)
PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)

echo "✓ Current IP: $PUBLIC_IP"
echo "✓ Current DNS: $PUBLIC_DNS"

# Backup and update .env
cd /opt/ciso-assistant/backend
cp .env .env.backup-$(date +%Y%m%d-%H%M%S)

# Update configuration
sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=127.0.0.1,localhost,::1,${PRIVATE_IP},${PUBLIC_IP},${PUBLIC_DNS}|" .env
sed -i "s|^CSRF_TRUSTED_ORIGINS=.*|CSRF_TRUSTED_ORIGINS=http://${PUBLIC_DNS},http://${PUBLIC_IP}|" .env
sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=http://${PUBLIC_DNS}|" .env

echo "✓ Configuration updated"

# Restart services
systemctl restart ciso-backend
sleep 2
systemctl reload caddy 2>/dev/null || true

if systemctl is-active --quiet ciso-backend; then
    echo ""
    echo "✅ CSRF Configuration Fixed!"
    echo ""
    echo "📌 Now do this:"
    echo "   1. Clear browser cookies/cache"
    echo "   2. Go to: http://$PUBLIC_IP"
    echo "   3. Login: admin3@example.com / 123456"
    echo "   4. Should work now!"
else
    echo "❌ Backend failed to start - check logs"
    exit 1
fi
SCRIPT_END
```

## That's It!

The script:
- ✅ Gets current EC2 IP/DNS automatically
- ✅ Updates `ALLOWED_HOSTS` with current IPs
- ✅ Updates `CSRF_TRUSTED_ORIGINS` for current domain
- ✅ Restarts backend service
- ✅ Creates backup automatically

## After Running

1. **Clear browser cookies** (F12 → Application → Clear site data)
2. **Navigate to your EC2 IP** (the script will show you which one)
3. **Try login** - should work now!

## Why This Happened

Your EC2 IP changed (probably after reboot), but the backend `.env` still had the old IP `52.77.251.156` instead of the new one `13.251.14.119`. Django's CSRF protection rejected the login because the origin didn't match.

## Alternative: Full Script

If you want more verbose output, upload and run:
```bash
sudo bash fix-backend-csrf.sh
```

## If You Need Elastic IP

To prevent this from happening again after every reboot:
```bash
# Allocate and associate an Elastic IP in AWS Console
# EC2 → Elastic IPs → Allocate → Associate with your instance
```

Then you won't need to update configuration after reboots.
