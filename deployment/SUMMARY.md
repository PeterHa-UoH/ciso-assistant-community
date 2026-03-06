# EC2 Deployment Scripts - Summary

## 📦 Created Files

### 1. **install-ec2-amazon-linux-2023.sh** (15 KB)
Main installation script for Amazon Linux 2023 EC2 instances.

**Features:**
- ✅ Installs all system dependencies (Python 3.11, Node.js 20, PostgreSQL 15)
- ✅ Sets up PostgreSQL database with auto-generated secure credentials
- ✅ Installs Poetry for Python dependency management
- ✅ Configures Django backend with environment variables
- ✅ Runs database migrations and loads libraries
- ✅ Builds frontend with pnpm
- ✅ Installs and configures Caddy reverse proxy
- ✅ Creates systemd services for auto-start (backend, frontend, huey worker)
- ✅ Configures firewall rules
- ✅ Performs health checks
- ✅ Generates installation summary

**Usage:**
```bash
sudo ./install-ec2-amazon-linux-2023.sh
```

### 2. **package-for-s3.sh** (14 KB)
Packaging script to bundle the application for S3 deployment.

**Features:**
- ✅ Creates clean copy of backend and frontend (excludes build artifacts)
- ✅ Includes installation and test scripts
- ✅ Generates comprehensive deployment guide
- ✅ Creates package info file
- ✅ Produces compressed tarball
- ✅ Provides upload instructions

**Usage:**
```bash
./package-for-s3.sh
```

**Output:**
- Package: `/tmp/ciso-assistant-ec2-package-<timestamp>.tar.gz`
- Upload instructions: `/tmp/ciso-assistant-ec2-package-<timestamp>-upload-instructions.txt`

### 3. **EC2_DEPLOYMENT_README.md** (13 KB)
Comprehensive documentation for EC2 deployment.

**Contents:**
- 📖 Quick start guide (S3 deployment & direct installation)
- 📖 Detailed script descriptions
- 📖 EC2 requirements and recommendations
- 📖 Installation directory structure
- 📖 Service management commands
- 📖 Database management (backup/restore)
- 📖 Security configuration (HTTPS, firewall)
- 📖 Update procedures
- 📖 Troubleshooting guide
- 📖 Performance tuning
- 📖 Monitoring setup

## 🚀 Deployment Workflow

### Option 1: S3 Deployment (Recommended)

```bash
# Step 1: Package (on development machine)
cd ~/Downloads/droid-project/ciso-assistant-community/deployment
./package-for-s3.sh

# Step 2: Upload to S3
aws s3 cp /tmp/ciso-assistant-ec2-package-*.tar.gz s3://your-bucket/

# Step 3: On EC2 Instance
aws s3 cp s3://your-bucket/ciso-assistant-ec2-package-*.tar.gz .
tar -xzf ciso-assistant-ec2-package-*.tar.gz
cd ciso-assistant-ec2-package-*/
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/
chmod +x install-ec2-amazon-linux-2023.sh
sudo ./install-ec2-amazon-linux-2023.sh

# Step 4: Create admin user
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"

# Step 5: Test installation
./test-installation.sh

# Step 6: Access application
# Open browser: http://your-ec2-public-ip
```

### Option 2: Direct Installation

```bash
# On EC2 Instance
git clone https://github.com/intuitem/ciso-assistant-community.git
cd ciso-assistant-community
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/
cd deployment
chmod +x install-ec2-amazon-linux-2023.sh
sudo ./install-ec2-amazon-linux-2023.sh
```

## 🏗️ Architecture

```
┌─────────────────────────────────────────┐
│           Internet/Users                │
└────────────────┬────────────────────────┘
                 │ HTTP/HTTPS
                 ▼
        ┌────────────────┐
        │  Caddy (Port 80)│
        │  Reverse Proxy  │
        └────────┬────────┘
                 │
        ┌────────┴────────┐
        │                 │
        ▼                 ▼
┌──────────────┐  ┌──────────────┐
│   Frontend   │  │   Backend    │
│  (Node.js)   │  │  (Gunicorn)  │
│  Port 3000   │  │  Port 8000   │
└──────────────┘  └───────┬──────┘
                          │
                  ┌───────┼────────┐
                  │       │        │
                  ▼       ▼        ▼
          ┌──────────┐ ┌──────────┐
          │PostgreSQL│ │   Huey   │
          │   :5432  │ │  Worker  │
          └──────────┘ └──────────┘
```

## 📋 Installation Details

### System Requirements
- **OS**: Amazon Linux 2023
- **Instance**: t3.medium minimum (2 vCPU, 4 GB RAM)
- **Storage**: 20 GB minimum (30 GB recommended)
- **Ports**: 80, 443, 22

### Installed Components

| Component | Version | Purpose |
|-----------|---------|---------|
| Python | 3.11 | Backend runtime |
| Node.js | 20.x | Frontend runtime |
| PostgreSQL | 15 | Database |
| Poetry | latest | Python dependency manager |
| pnpm | 10.16.1 | Node.js package manager |
| Caddy | 2.x | Reverse proxy |
| Gunicorn | 23.x | WSGI HTTP server |

### Services Created

| Service | Description | Port |
|---------|-------------|------|
| ciso-backend.service | Django application (Gunicorn) | 8000 |
| ciso-frontend.service | SvelteKit application (Node.js) | 3000 |
| ciso-huey.service | Background task worker | - |
| caddy.service | Reverse proxy | 80 |
| postgresql.service | Database | 5432 |

## 🔐 Security Features

- ✅ Auto-generated database password (stored securely)
- ✅ Auto-generated Django secret key
- ✅ Services run as dedicated user (cisoapp)
- ✅ Firewall configuration (firewalld)
- ✅ HTTPS support via Caddy (with domain)
- ✅ PostgreSQL local connections only

## 🧪 Testing

The installation includes automated testing:

```bash
./test-installation.sh
```

**Tests performed:**
- ✅ PostgreSQL service status
- ✅ Backend service status
- ✅ Frontend service status
- ✅ Huey worker status
- ✅ Caddy service status
- ✅ Backend API endpoint (http://localhost:8000/api/build)
- ✅ Frontend endpoint (http://localhost:3000)
- ✅ Reverse proxy (http://localhost/)
- ✅ Database connectivity

## 📊 What Gets Installed

### Directory Structure
```
/opt/ciso-assistant/
├── backend/              # Django application
│   ├── .env             # Environment configuration
│   ├── ciso_assistant/  # Main Django project
│   ├── core/            # Core models
│   ├── iam/             # Identity and access
│   ├── library/         # Risk frameworks
│   └── manage.py
├── frontend/            # SvelteKit application
│   ├── build/          # Production build
│   ├── src/            # Source code
│   └── package.json
├── db/                 # Database data directory
├── logs/               # Application logs
├── static/             # Static files (CSS, JS, images)
├── media/              # User uploads
└── INSTALLATION_INFO.txt  # Installation summary with credentials

/home/cisoapp/
└── .local/bin/poetry   # Poetry installation

/etc/systemd/system/
├── ciso-backend.service
├── ciso-frontend.service
└── ciso-huey.service

/etc/caddy/
└── Caddyfile
```

## 💾 Database Configuration

After installation, database credentials are saved in:
- `/opt/ciso-assistant/INSTALLATION_INFO.txt`
- `/opt/ciso-assistant/backend/.env`

**Default database:**
- Name: `ciso_assistant`
- User: `ciso_assistant`
- Password: Auto-generated 32-character secure password
- Host: `localhost`
- Port: `5432`

## 🔧 Post-Installation Tasks

1. **Create Superuser** (required):
   ```bash
   sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"
   ```

2. **Configure Domain** (optional, for HTTPS):
   ```bash
   sudo nano /etc/caddy/Caddyfile
   # Update with your domain
   sudo systemctl restart caddy
   ```

3. **Set up Backups** (recommended):
   ```bash
   # Add to crontab
   0 2 * * * /usr/bin/sudo -u postgres pg_dump ciso_assistant | gzip > /backups/ciso-$(date +\%Y\%m\%d).sql.gz
   ```

4. **Enable Monitoring** (recommended):
   - Install CloudWatch agent
   - Monitor systemd services
   - Track database metrics

## 📚 Documentation Files

All documentation is included in the package:

1. **EC2_DEPLOYMENT_README.md**: Complete deployment guide (this file)
2. **DEPLOYMENT_GUIDE.md**: Generated in package, detailed step-by-step instructions
3. **PACKAGE_INFO.txt**: Package metadata and contents
4. **INSTALLATION_INFO.txt**: Created after installation, contains credentials and config

## 🆘 Support & Troubleshooting

### Quick Diagnostics

```bash
# Check all services
sudo systemctl status ciso-*

# View recent logs
sudo journalctl -u ciso-* -n 200

# Test endpoints
curl http://localhost:8000/api/build
curl http://localhost:3000
curl http://localhost/

# Run full test suite
./test-installation.sh
```

### Common Issues

| Issue | Solution |
|-------|----------|
| Backend won't start | Check PostgreSQL is running, verify credentials |
| Frontend won't start | Check build completed, verify .env file exists |
| 502 Bad Gateway | Backend not responding, check logs |
| Database connection failed | Verify PostgreSQL service, check credentials |
| Port already in use | Check for conflicting services on ports 8000, 3000 |

### Getting Help

1. Review logs: `sudo journalctl -u ciso-* -n 500`
2. Check installation info: `cat /opt/ciso-assistant/INSTALLATION_INFO.txt`
3. Run diagnostics: `./test-installation.sh`
4. GitHub Issues: https://github.com/intuitem/ciso-assistant-community/issues

## 🎯 Production Checklist

Before going to production:

- [ ] Configure HTTPS with domain name
- [ ] Set up automated database backups to S3
- [ ] Configure CloudWatch monitoring
- [ ] Enable CloudWatch Logs for application logs
- [ ] Set up Auto Scaling (if needed)
- [ ] Configure Application Load Balancer
- [ ] Review and harden security groups
- [ ] Enable AWS Backup for EC2 volumes
- [ ] Set up alerts (CPU, memory, disk, service health)
- [ ] Document disaster recovery procedures
- [ ] Test backup and restore procedures
- [ ] Review and tune Gunicorn worker count
- [ ] Optimize PostgreSQL configuration
- [ ] Enable log rotation
- [ ] Set up update schedule

## 📈 Next Steps

1. **Test the package creation**:
   ```bash
   cd ~/Downloads/droid-project/ciso-assistant-community/deployment
   ./package-for-s3.sh
   ```

2. **Upload to S3**:
   ```bash
   aws s3 cp /tmp/ciso-assistant-ec2-package-*.tar.gz s3://your-bucket/
   ```

3. **Deploy to EC2**:
   Follow instructions in `EC2_DEPLOYMENT_README.md`

4. **Verify installation**:
   Run `test-installation.sh` on EC2 instance

## 🙏 Credits

- **CISO Assistant Community**: https://github.com/intuitem/ciso-assistant-community
- **Deployment Scripts**: Created for Amazon Linux 2023 non-Docker deployment
