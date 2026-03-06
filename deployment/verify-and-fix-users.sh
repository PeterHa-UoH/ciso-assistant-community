#!/bin/bash
###############################################################################
# Verify and Fix Users - Check folder and user_groups assignments
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE}  Verify User Assignments${NC}"
echo -e "${BLUE}==========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

BACKEND_DIR="/opt/ciso-assistant/backend"
APP_USER="cisoapp"
POETRY_BIN="/home/$APP_USER/.local/bin/poetry"

echo -e "${YELLOW}Checking user assignments...${NC}"
echo ""

# Check all users
sudo -u $APP_USER bash -c "cd $BACKEND_DIR && source .env && $POETRY_BIN run python manage.py shell << 'EOF'
from django.contrib.auth import get_user_model
from iam.models import UserGroup, Folder

User = get_user_model()

print('=' * 60)
print('USERS IN DATABASE:')
print('=' * 60)

for user in User.objects.all():
    print(f'\nUser: {user.email}')
    print(f'  - Is Superuser: {user.is_superuser}')
    print(f'  - Is Active: {user.is_active}')
    print(f'  - Folder: {user.folder.name if user.folder else \"NO FOLDER\"}')
    print(f'  - User Groups: {[g.name for g in user.user_groups.all()]}')
    print(f'  - Is Admin: {user.is_admin()}')

print('\n' + '=' * 60)
print('USER GROUPS:')
print('=' * 60)
for ug in UserGroup.objects.all():
    users = ug.user_set.all()
    print(f'\n{ug.name}: {ug.user_set.count()} users')
    for u in users:
        print(f'  - {u.email}')

print('\n' + '=' * 60)
print('FOLDERS:')
print('=' * 60)
for folder in Folder.objects.all():
    print(f'\n{folder.name} ({folder.content_type})')
    users = User.objects.filter(folder=folder)
    print(f'  Users: {users.count()}')
    for u in users:
        print(f'    - {u.email}')
EOF
"

echo ""
echo -e "${GREEN}Done!${NC}"
