#!/bin/bash
###############################################################################
# Create CISO Assistant Users
#
# Creates 3 new superusers:
# - anhndh2@example.com
# - anhhtq3@example.com
# - huongntt95@example.com
#
# All with password: 123456Abc@
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE}  CISO Assistant - Create Superusers${NC}"
echo -e "${BLUE}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Define users
USERS=(
    "anhndh2@example.com"
    "anhhtq3@example.com"
    "huongntt95@example.com"
)
PASSWORD="123456Abc@"

BACKEND_DIR="/opt/ciso-assistant/backend"
APP_USER="cisoapp"
POETRY_BIN="/home/$APP_USER/.local/bin/poetry"

# Check if paths exist
if [ ! -d "$BACKEND_DIR" ]; then
    echo -e "${RED}Error: Backend directory not found at $BACKEND_DIR${NC}"
    exit 1
fi

if [ ! -f "$POETRY_BIN" ]; then
    echo -e "${RED}Error: Poetry not found at $POETRY_BIN${NC}"
    exit 1
fi

echo -e "${YELLOW}Creating superusers...${NC}"
echo ""

for USER_EMAIL in "${USERS[@]}"; do
    echo -e "  Creating: ${BLUE}$USER_EMAIL${NC}"
    
    # Create superuser using Django shell with Poetry
    sudo -u $APP_USER bash -c "cd $BACKEND_DIR && source .env && $POETRY_BIN run python manage.py shell << 'EOF'
from django.contrib.auth import get_user_model
from allauth.account.models import EmailAddress

User = get_user_model()
email = '$USER_EMAIL'
password = '$PASSWORD'

if User.objects.filter(email=email).exists():
    user = User.objects.get(email=email)
    print(f'  ⚠️  User {email} already exists')
    
    # Make sure email is verified
    email_obj, created = EmailAddress.objects.get_or_create(
        user=user,
        email=email,
        defaults={'verified': True, 'primary': True}
    )
    if not email_obj.verified:
        email_obj.verified = True
        email_obj.primary = True
        email_obj.save()
        print(f'  ✓ Email verified for {email}')
    else:
        print(f'  ✓ Email already verified for {email}')
else:
    user = User.objects.create_superuser(
        email=email,
        password=password
    )
    print(f'  ✓ Superuser {email} created successfully')
    
    # Double-check EmailAddress is created and verified
    email_obj, created = EmailAddress.objects.get_or_create(
        user=user,
        email=email,
        defaults={'verified': True, 'primary': True}
    )
    if created:
        print(f'  ✓ Email address entry created and verified')
    else:
        if not email_obj.verified:
            email_obj.verified = True
            email_obj.primary = True
            email_obj.save()
            print(f'  ✓ Email verified')
EOF
"
    echo ""
done

echo -e "${GREEN}==========================================${NC}"
echo -e "${GREEN}✅ User Creation Complete!${NC}"
echo -e "${GREEN}==========================================${NC}"
echo ""
echo -e "${BLUE}Created users:${NC}"
for USER_EMAIL in "${USERS[@]}"; do
    echo -e "  • ${GREEN}$USER_EMAIL${NC}"
done
echo ""
echo -e "${BLUE}Password for all users:${NC} ${GREEN}$PASSWORD${NC}"
echo ""
echo -e "${YELLOW}Note:${NC} These are superusers with full administrator access."
echo ""
echo -e "${GREEN}Done!${NC}"
