# CISO Assistant - EC2 Deployment Without Docker

This directory contains scripts to deploy CISO Assistant on Amazon Linux 2023 EC2 instances **without using Docker**.

## 📋 Overview

The deployment includes:
- **Backend**: Django application with PostgreSQL database
- **Frontend**: SvelteKit application (built and served via Node.js)
- **Reverse Proxy**: Caddy web server
- **Background Workers**: Huey task queue
- **Auto-start**: Systemd services for all components
- **Automated Testing**: Health check and validation scripts

## 🚀 Quick Start

### Option 1: Package and Deploy via S3 (Recommended)

**Step 1: Package the application**
```bash
cd deployment
./package-for-s3.sh
```

This creates a tarball: `ciso-assistant-ec2-package-<timestamp>.tar.gz` in `/tmp/`

**Step 2: Upload to S3**
```bash
aws s3 cp /tmp/ciso-assistant-ec2-package-*.tar.gz s3://your-bucket/
```

**Step 3: On EC2 Instance**
```bash
# Download package
aws s3 cp s3://your-bucket/ciso-assistant-ec2-package-*.tar.gz .

# Extract
tar -xzf ciso-assistant-ec2-package-*.tar.gz
cd ciso-assistant-ec2-package-*/

# Prepare application
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/

# Install
chmod +x install-ec2-amazon-linux-2023.sh
sudo ./install-ec2-amazon-linux-2023.sh
```

**Step 4: Create Admin User**
```bash
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"
```

**Step 5: Access**
Open browser: `http://your-ec2-public-ip`

### Option 2: Direct Installation from Git

```bash
# Clone repository on EC2
git clone https://github.com/intuitem/ciso-assistant-community.git
cd ciso-assistant-community

# Prepare application
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/

# Run installation
cd deployment
chmod +x install-ec2-amazon-linux-2023.sh
sudo ./install-ec2-amazon-linux-2023.sh
```

## 📦 Scripts

### 1. `install-ec2-amazon-linux-2023.sh`
Main installation script that:
- Installs system dependencies (Python 3.11, Node.js 20, PostgreSQL 15)
- Sets up PostgreSQL database with secure credentials
- Installs backend dependencies via Poetry
- Builds frontend application
- Configures systemd services
- Sets up Caddy reverse proxy
- Configures firewall rules
- Performs health checks

**Usage:**
```bash
sudo ./install-ec2-amazon-linux-2023.sh
```

**Environment Variables (optional):**
```bash
PUBLIC_URL=http://your-domain.com sudo ./install-ec2-amazon-linux-2023.sh
```

### 2. `package-for-s3.sh`
Packages the application for S3 deployment:
- Creates clean copy without build artifacts
- Includes installation and test scripts
- Generates deployment documentation
- Creates compressed tarball

**Usage:**
```bash
./package-for-s3.sh
```

**Output:**
- Package: `/tmp/ciso-assistant-ec2-package-<timestamp>.tar.gz`
- Instructions: `/tmp/ciso-assistant-ec2-package-<timestamp>-upload-instructions.txt`

### 3. `test-installation.sh`
Validates the installation:
- Checks all services are running
- Tests HTTP endpoints
- Validates database connectivity
- Reports status of each component

**Usage:**
```bash
./test-installation.sh
```

## 🖥️ EC2 Requirements

### Minimum Specifications
- **Instance Type**: t3.medium (2 vCPU, 4 GB RAM)
- **Storage**: 20 GB gp3 (30 GB recommended)
- **OS**: Amazon Linux 2023
- **Architecture**: x86_64 or ARM64 (Graviton)

### Recommended Specifications (Production)
- **Instance Type**: t3.large or t3.xlarge
- **Storage**: 50 GB gp3 with 3000 IOPS
- **OS**: Amazon Linux 2023
- **Network**: Enhanced networking enabled

### Security Group
Allow inbound traffic:
- Port 80 (HTTP)
- Port 443 (HTTPS)
- Port 22 (SSH) - from your IP only

### IAM Role (if using S3)
Attach policy with S3 read permissions:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::your-bucket/*",
        "arn:aws:s3:::your-bucket"
      ]
    }
  ]
}
```

## 📁 Installation Structure

After installation, the following structure is created:

```
/opt/ciso-assistant/
├── backend/              # Django application
│   ├── .env             # Environment configuration
│   ├── manage.py
│   └── ...
├── frontend/            # SvelteKit application
│   ├── build/          # Production build
│   └── ...
├── db/                 # Database files (if using SQLite)
├── logs/               # Application logs
├── static/             # Static files
├── media/              # User uploads
└── INSTALLATION_INFO.txt

/home/cisoapp/          # Application user home
└── .local/bin/poetry   # Poetry installation

/etc/systemd/system/
├── ciso-backend.service
├── ciso-frontend.service
└── ciso-huey.service

/etc/caddy/
└── Caddyfile
```

## 🔧 Service Management

### Systemd Services

**Backend (Gunicorn)**
```bash
sudo systemctl status ciso-backend
sudo systemctl start ciso-backend
sudo systemctl stop ciso-backend
sudo systemctl restart ciso-backend
sudo journalctl -u ciso-backend -f
```

**Frontend (Node.js)**
```bash
sudo systemctl status ciso-frontend
sudo systemctl start ciso-frontend
sudo systemctl stop ciso-frontend
sudo systemctl restart ciso-frontend
sudo journalctl -u ciso-frontend -f
```

**Background Worker (Huey)**
```bash
sudo systemctl status ciso-huey
sudo systemctl start ciso-huey
sudo systemctl stop ciso-huey
sudo systemctl restart ciso-huey
sudo journalctl -u ciso-huey -f
```

**Reverse Proxy (Caddy)**
```bash
sudo systemctl status caddy
sudo systemctl restart caddy
sudo journalctl -u caddy -f
```

### Restart All Services
```bash
sudo systemctl restart ciso-backend ciso-huey ciso-frontend caddy
```

## 🗄️ Database Management

### PostgreSQL Configuration
- **Database**: ciso_assistant
- **User**: ciso_assistant
- **Password**: Auto-generated (stored in `/opt/ciso-assistant/INSTALLATION_INFO.txt`)
- **Port**: 5432

### Backup Database
```bash
sudo -u postgres pg_dump ciso_assistant > backup-$(date +%Y%m%d).sql

# Or with compression
sudo -u postgres pg_dump ciso_assistant | gzip > backup-$(date +%Y%m%d).sql.gz
```

### Restore Database
```bash
# Stop backend first
sudo systemctl stop ciso-backend ciso-huey

# Restore
sudo -u postgres psql ciso_assistant < backup-20240101.sql

# Start backend
sudo systemctl start ciso-backend ciso-huey
```

### Database Access
```bash
# Connect as postgres user
sudo -u postgres psql ciso_assistant

# Connect as app user
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && psql -h localhost -U ciso_assistant ciso_assistant"
```

## 🔐 Security Configuration

### HTTPS Setup (Production)

**Method 1: Using Caddy with Domain**
```bash
# Edit Caddyfile
sudo nano /etc/caddy/Caddyfile
```

Update to:
```
your-domain.com {
    reverse_proxy /api/* localhost:8000
    reverse_proxy /* localhost:3000
}
```

```bash
# Restart Caddy (will auto-obtain SSL certificate)
sudo systemctl restart caddy
```

**Method 2: AWS Load Balancer**
- Create Application Load Balancer
- Configure SSL certificate in ACM
- Point to EC2 instance
- Update ALLOWED_HOSTS in backend

### Firewall Configuration
```bash
# Enable firewall
sudo systemctl enable firewalld
sudo systemctl start firewalld

# Allow HTTP/HTTPS
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --permanent --add-service=https
sudo firewall-cmd --reload
```

### Security Hardening
1. **Keep system updated**:
   ```bash
   sudo dnf update -y
   ```

2. **Use strong passwords**: Generated automatically during installation

3. **Restrict SSH**: Configure security group to allow SSH only from your IP

4. **Enable CloudWatch**: Monitor logs and metrics

5. **Regular backups**: Automate database backups to S3

## 🔄 Updating the Application

### Update Process
```bash
# 1. Backup database
sudo -u postgres pg_dump ciso_assistant > backup-pre-update.sql

# 2. Stop services
sudo systemctl stop ciso-backend ciso-frontend ciso-huey

# 3. Download new package
aws s3 cp s3://your-bucket/ciso-assistant-ec2-package-new.tar.gz .
tar -xzf ciso-assistant-ec2-package-new.tar.gz

# 4. Update backend
sudo cp -r ciso-assistant-ec2-package-new/backend/* /opt/ciso-assistant/backend/
cd /opt/ciso-assistant/backend
sudo -u cisoapp bash -c "/home/cisoapp/.local/bin/poetry install --no-dev"
sudo -u cisoapp bash -c "source .env && /home/cisoapp/.local/bin/poetry run python manage.py migrate"
sudo -u cisoapp bash -c "source .env && /home/cisoapp/.local/bin/poetry run python manage.py storelibraries"
sudo -u cisoapp bash -c "source .env && /home/cisoapp/.local/bin/poetry run python manage.py collectstatic --noinput"

# 5. Update frontend
sudo cp -r ciso-assistant-ec2-package-new/frontend/* /opt/ciso-assistant/frontend/
cd /opt/ciso-assistant/frontend
sudo -u cisoapp bash -c "pnpm install"
sudo -u cisoapp bash -c "pnpm run build"

# 6. Start services
sudo systemctl start ciso-backend ciso-huey ciso-frontend

# 7. Test
./test-installation.sh
```

## 🐛 Troubleshooting

### Backend Won't Start

**Check logs:**
```bash
sudo journalctl -u ciso-backend -n 100 --no-pager
```

**Common issues:**
1. **Database connection**: Check PostgreSQL is running
   ```bash
   sudo systemctl status postgresql
   ```

2. **Port in use**: Check if port 8000 is available
   ```bash
   sudo netstat -tlnp | grep 8000
   ```

3. **Permission issues**: Verify ownership
   ```bash
   sudo chown -R cisoapp:cisoapp /opt/ciso-assistant
   ```

### Frontend Won't Start

**Check logs:**
```bash
sudo journalctl -u ciso-frontend -n 100 --no-pager
```

**Common issues:**
1. **Build not completed**: Rebuild frontend
   ```bash
   cd /opt/ciso-assistant/frontend
   sudo -u cisoapp pnpm run build
   ```

2. **Environment variables**: Check .env file exists
   ```bash
   cat /opt/ciso-assistant/frontend/.env
   ```

### Database Connection Failed

**Test connection:**
```bash
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py check"
```

**Reset database password:**
```bash
sudo -u postgres psql -c "ALTER USER ciso_assistant WITH PASSWORD 'new_password';"
# Update in /opt/ciso-assistant/backend/.env
```

### Caddy Issues

**Check configuration:**
```bash
sudo caddy validate --config /etc/caddy/Caddyfile
```

**View logs:**
```bash
sudo journalctl -u caddy -f
```

### Performance Issues

**Monitor resources:**
```bash
htop
```

**Adjust Gunicorn workers:**
```bash
sudo nano /etc/systemd/system/ciso-backend.service
# Change --workers based on CPU: 2-4 × number of cores
sudo systemctl daemon-reload
sudo systemctl restart ciso-backend
```

**Enable database query logging:**
```bash
# Edit backend settings
sudo nano /opt/ciso-assistant/backend/.env
# Add: DJANGO_DEBUG=True (only for debugging, not production!)
```

## 📊 Monitoring

### System Resources
```bash
# CPU and Memory
htop

# Disk usage
df -h

# Service status
systemctl status ciso-*
```

### Application Logs
```bash
# All services
sudo journalctl -u ciso-* -f

# Backend only
sudo journalctl -u ciso-backend -f

# Last 1000 lines
sudo journalctl -u ciso-backend -n 1000 --no-pager
```

### Health Checks
```bash
# Backend API
curl http://localhost:8000/api/build

# Frontend
curl http://localhost:3000

# Through Caddy
curl http://localhost/
```

### CloudWatch Integration (Optional)
Install CloudWatch agent:
```bash
sudo dnf install amazon-cloudwatch-agent
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-config-wizard
```

## 🎯 Performance Tuning

### PostgreSQL Optimization
```bash
sudo nano /var/lib/pgsql/data/postgresql.conf
```

Recommended settings for t3.medium:
```
shared_buffers = 1GB
effective_cache_size = 3GB
maintenance_work_mem = 256MB
checkpoint_completion_target = 0.9
wal_buffers = 16MB
default_statistics_target = 100
random_page_cost = 1.1
effective_io_concurrency = 200
work_mem = 5242kB
min_wal_size = 1GB
max_wal_size = 4GB
```

### Backend Scaling
Adjust workers in `/etc/systemd/system/ciso-backend.service`:
- **t3.medium** (2 vCPU): 3-4 workers
- **t3.large** (2 vCPU): 3-4 workers
- **t3.xlarge** (4 vCPU): 6-8 workers

### Frontend Caching
Enable in `/etc/caddy/Caddyfile`:
```
:80 {
    encode gzip zstd
    
    @static {
        path *.js *.css *.png *.jpg *.jpeg *.gif *.ico *.svg
    }
    header @static Cache-Control "public, max-age=31536000, immutable"
    
    reverse_proxy /api/* localhost:8000
    reverse_proxy /* localhost:3000
}
```

## 📚 Additional Resources

- **Main Repository**: https://github.com/intuitem/ciso-assistant-community
- **Documentation**: https://intuitem.gitbook.io/ciso-assistant
- **Installation Info**: `/opt/ciso-assistant/INSTALLATION_INFO.txt`
- **AWS Documentation**: https://docs.aws.amazon.com/linux/al2023/

## 🆘 Support

For issues and questions:
1. Check logs: `sudo journalctl -u ciso-* -n 500`
2. Run tests: `./test-installation.sh`
3. Review: `/opt/ciso-assistant/INSTALLATION_INFO.txt`
4. GitHub Issues: https://github.com/intuitem/ciso-assistant-community/issues

## 📝 License

See LICENSE files in the main repository.
