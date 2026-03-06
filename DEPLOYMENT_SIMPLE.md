# 🚀 CISO Assistant - Simple 4-Step Deployment

## 📋 **Your Perfect Workflow: Web Upload → SSM Copy-Paste → Bash Deploy → Droid Troubleshoot**

---

## ⚡ **QUICK REFERENCE** (Just copy these commands)

### **Step 1: Create Package**
```bash
cd /Users/phuhd/Downloads/droid-project/ciso-assistant-community
./deployment/package.sh
```

### **Step 2: Upload to S3 (Web Browser)**
1. S3 Console → `ap-southeast-1` → Your Bucket
2. Create folder: `ciso-assistant/`
3. Upload: `deployment/packages/ciso-assistant-community-latest-*.tar.gz`

### **Step 3: SSM Manager Deploy**
```bash
# In SSM Manager session:
mkdir -p /opt/ciso-assistant && cd /opt/ciso-assistant

# Download from S3
sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz .

# Extract and install
sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1
sudo rm *.tar.gz
sudo chmod +x install.sh
sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log
```

### **Step 4: Access & Troubleshoot**
```bash
🌐 URL: https://<EC2_PUBLIC_IP>:8443
👤 Login: admin@localhost / admin123

📋 Troubleshoot:
cat /tmp/ciso-assistant-install.log | tail -20
docker ps
curl -k https://localhost:8443
```

---

## 🎯 **Detailed Instructions**

### **📦 Step 1: Create Deployment Package**
```bash
# Navigate to repository
cd /Users/phuhd/Downloads/droid-project/ciso-assistant-community

# Create package (takes ~30 seconds)
./deployment/package.sh

# Result: deployment/packages/ciso-assistant-community-latest-YYYYMMDD_HHMMSS.tar.gz
```

### **🌐 Step 2: Upload to S3 via Web Browser**
1. **AWS Console** → **S3** → **ap-southeast-1**
2. Click your bucket name
3. Click "Create folder" → Name: `ciso-assistant`
4. Click the `ciso-assistant` folder
5. Click "Upload" → Add files → Select your `.tar.gz` file
6. Upload the package to `s3://your-bucket/ciso-assistant/`

### **🔧 Step 3: Deploy with SSM Manager**
#### **3.1 Connect to Instance**
1. **AWS Console** → **Systems Manager** → **Session Manager**
2. Select your EC2 instance → Click "Connect"
3. Chrome SSM Manager session opens

#### **3.2 Copy-Paste Deployment Commands**
```bash
# ONE COMMAND - Copy this entire block and paste in SSM:
mkdir -p /opt/ciso-assistant && cd /opt/ciso-assistant && sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz . && sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1 && sudo rm *.tar.gz && sudo chmod +x install.sh && sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log

# OR Step-by-Step (if you prefer):
mkdir -p /opt/ciso-assistant
cd /opt/ciso-assistant
sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz .
sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1
sudo rm *.tar.gz
sudo chmod +x install.sh
sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log
```

#### **3.3 Watch Installation Progress**
```
🚀 CISO Assistant Manual Installer (SSM Ready)
====================================
✅ Logging system initialized
✅ Prerequisites checked
✅ Instance information detected
✅ Dependencies installation completed
✅ Firewall setup completed
✅ Environment configuration completed
✅ Services started successfully
✅ Superuser created: admin@localhost
🔑 Default password: admin123
✅ Installation verification completed successfully

🌐 Access URL: https://<PUBLIC_IP>:8443
🎉 Installation complete!
```

### **✅ Step 4: Access & Troubleshoot**
#### **Access Application:**
- **URL**: `https://<EC2_PUBLIC_IP>:8443`
- **Login**: `admin@localhost` / `admin123`
- **⚠️  Change password immediately!**

#### **Droid CLI Troubleshooting:**

**📋 Check Installation Status:**
```bash
# Main installation log
cat /tmp/ciso-assistant-install.log | tail -20

# Check for errors
grep -i "error\|failed" /tmp/ciso-assistant-install.log

# Quick health check
docker ps | grep -E "backend|huey|frontend|caddy"
```

**🔧 Service Management:**
```bash
# Check service status
cd /opt/ciso-assistant && sudo docker-compose ps

# Restart services
cd /opt/ciso-assistant && sudo docker-compose restart

# Stop services
cd /opt/ciso-assistant && sudo docker-compose down
```

**🐛 Container Troubleshooting:**
```bash
# Detailed container logs
cd /opt/ciso-assistant && sudo docker-compose logs

# Backend logs specifically
cd /opt/ciso-assistant && sudo docker-compose logs backend

# Follow logs in real-time
cd /opt/ciso-assistant && sudo docker-compose logs -f
```

**🌐 Network Verification:**
```bash
# Test application response
curl -k -I https://localhost:8443

# Check port binding
sudo netstat -tlnp | grep 8443

# Check firewall
sudo firewall-cmd --list-ports
```

---

## 🎯 **Expected Installation Time: 5-10 Minutes**

### **What You'll See During Installation:**
- ⏳ System updates (1-2 minutes)
- 📦 Docker installation (1 minute)
- 🔥 Firewall setup (10 seconds)
- 🚀 Service startup (2-3 minutes)
- ✅ Verification (30 seconds)

### **Success Indicators:**
- **4 containers running**: `docker ps | grep -c "backend\|huey\|frontend\|caddy"` = 4
- **Application responsive**: `curl -k https://localhost:8443` = HTTP 200
- **Login successful**: Can access web interface

---

## 🚨 **Common Issues & Quick Fixes**

### **Docker Issues:**
```bash
# Check Docker status
sudo systemctl status docker

# Restart Docker
sudo systemctl restart docker

# Check Docker images
sudo docker images | grep ciso-assistant
```

### **Port Issues:**
```bash
# Port 8443 not accessible?
sudo firewall-cmd --add-port=8443/tcp --permanent
sudo firewall-cmd --reload
```

### **Service Failures:**
```bash
# Restart all services
cd /opt/ciso-assistant && sudo docker-compose down && sudo docker-compose up -d

# Check individual service logs
cd /opt/ciso-assistant && sudo docker-compose logs backend
```

---

## 📚 **Complete Log Files for Droid CLI**

All logs are created at `/tmp/ciso-assistant/`:

| Log File | Purpose |
|----------|---------|
| `install.log` | Complete installation transcript |
| `errors.log` | Error messages only |
| `instance-info.log` | EC2 instance detection results |
| `final-config.log` | Final configuration settings |
| `verification-report.log` | Post-install verification status |

**Quick Access:**
```bash
ls /tmp/ciso-assistant/
cat /tmp/ciso-assistant/install.log | grep -E "ERROR|SUCCESS|COMPLETE"
```

---

## 🎉 **You're Ready!**

### **What You Have:**
- ✅ **Simple web upload** to S3
- ✅ **Copy-paste SSM deployment**
- ✅ **Comprehensive logging** for droid CLI
- ✅ **5-10 minute** install time
- ✅ **Zero SSH** dependency

### **Installation Commands (Ready to Copy):**
```bash
# Create package
./deployment/package.sh

# Deploy via SSM
mkdir -p /opt/ciso-assistant && cd /opt/ciso-assistant && sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz . && sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1 && sudo rm *.tar.gz && sudo chmod +x install.sh && sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log

# Troubleshoot
cat /tmp/ciso-assistant-install.log
docker ps
curl -k https://localhost:8443
```

**🚀 Your simplified deployment solution is ready!**
