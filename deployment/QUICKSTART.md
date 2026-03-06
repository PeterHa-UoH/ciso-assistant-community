# 🚀 Quick Start Guide - EC2 Deployment

## TL;DR

```bash
# On your local machine
cd deployment
./package-for-s3.sh
aws s3 cp /tmp/ciso-assistant-ec2-package-*.tar.gz s3://YOUR-BUCKET/

# On EC2 (Amazon Linux 2023)
aws s3 cp s3://YOUR-BUCKET/ciso-assistant-ec2-package-*.tar.gz .
tar -xzf ciso-assistant-ec2-package-*.tar.gz
cd ciso-assistant-ec2-package-*/
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/
sudo ./install-ec2-amazon-linux-2023.sh

# Create admin user
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"

# Access: http://YOUR-EC2-IP
```

## 📋 Prerequisites

- **EC2 Instance**: t3.medium, Amazon Linux 2023, 20+ GB storage
- **Security Group**: Allow ports 80, 443, 22
- **S3 Bucket**: For package storage (optional)
- **AWS CLI**: Configured on EC2 instance

## 🎯 Step-by-Step

### 1️⃣ Package the Application

```bash
cd ~/Downloads/droid-project/ciso-assistant-community/deployment
./package-for-s3.sh
```

Output: `/tmp/ciso-assistant-ec2-package-<timestamp>.tar.gz`

### 2️⃣ Upload to S3

```bash
aws s3 cp /tmp/ciso-assistant-ec2-package-*.tar.gz s3://your-bucket/
```

### 3️⃣ Deploy on EC2

```bash
# Download
aws s3 cp s3://your-bucket/ciso-assistant-ec2-package-*.tar.gz .

# Extract
tar -xzf ciso-assistant-ec2-package-*.tar.gz
cd ciso-assistant-ec2-package-*/

# Prepare
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/

# Install (takes 10-15 minutes)
chmod +x install-ec2-amazon-linux-2023.sh
sudo ./install-ec2-amazon-linux-2023.sh
```

### 4️⃣ Create Admin User

```bash
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"
```

### 5️⃣ Access Application

Open: `http://YOUR-EC2-PUBLIC-IP`

## ✅ Verify Installation

```bash
./test-installation.sh
```

Or manually:
```bash
sudo systemctl status ciso-backend ciso-frontend ciso-huey caddy
curl http://localhost:8000/api/build
curl http://localhost/
```

## 📝 Important Files After Installation

```
/opt/ciso-assistant/INSTALLATION_INFO.txt  # Credentials & config
/opt/ciso-assistant/backend/.env           # Backend environment
/opt/ciso-assistant/frontend/.env          # Frontend environment
```

## 🔧 Common Commands

```bash
# Service management
sudo systemctl status ciso-backend
sudo systemctl restart ciso-backend
sudo journalctl -u ciso-backend -f

# Database backup
sudo -u postgres pg_dump ciso_assistant > backup.sql

# View installation info
cat /opt/ciso-assistant/INSTALLATION_INFO.txt
```

## 🆘 Troubleshooting

**Service won't start:**
```bash
sudo journalctl -u ciso-backend -n 100
sudo systemctl status ciso-backend
```

**Database issues:**
```bash
sudo systemctl status postgresql
cat /opt/ciso-assistant/backend/.env
```

**Port conflicts:**
```bash
sudo netstat -tlnp | grep -E "8000|3000"
```

## 📚 Full Documentation

- **Complete Guide**: `EC2_DEPLOYMENT_README.md`
- **Summary**: `SUMMARY.md`
- **Package Details**: Included in tar.gz

## 🎉 Success!

Once installed, you should see:
- ✅ 4 services running (backend, frontend, huey, caddy)
- ✅ Application accessible at http://YOUR-EC2-IP
- ✅ Database configured and migrated
- ✅ All health checks passing

Login with your created superuser credentials!
