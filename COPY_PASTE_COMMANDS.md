# 🚀 CISO Assistant - Copy-Paste Deployment Commands

## ⚡ **ONE COMMAND DEPLOYMENT (Copy Entire Block)**

```bash
mkdir -p /opt/ciso-assistant && cd /opt/ciso-assistant && sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz . && sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1 && sudo rm *.tar.gz && sudo chmod +x install.sh && sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log
```

---

## 📋 **STEP-BY-STEP COMMANDS**

### **Create Package (on your local machine):**
```bash
cd /Users/phuhd/Downloads/droid-project/ciso-assistant-community
./deployment/package.sh
```

### **Upload to S3 (web browser):**
1. S3 Console → Your bucket → Create folder: `ciso-assistant/`
2. Upload: `deployment/packages/ciso-assistant-community-latest-*.tar.gz`

### **SSM Manager Deployment (copy-paste):**
```bash
# Setup directory
mkdir -p /opt/ciso-assistant
cd /opt/ciso-assistant

# Download from S3
sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz .

# Extract
sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1

# Cleanup
sudo rm *.tar.gz

# Make executable and install
sudo chmod +x install.sh
sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log
```

---

## 🔍 **ACCESS & TROUBLESHOOT**

### **Access Application:**
```
🌐 URL: https://<EC2_PUBLIC_IP>:8443
👤 Login: admin@localhost / admin123
```

### **Quick Check Commands:**
```bash
# Check installation
cat /tmp/ciso-assistant-install.log | tail -10

# Check services
docker ps | grep -E "backend|huey|frontend|caddy"

# Test application
curl -k https://localhost:8443
```

### **Detailed Troubleshooting:**
```bash
# Main log
cat /tmp/ciso-assistant-install.log

# Errors only
grep -i error /tmp/ciso-assistant-install.log

# All logs location
ls /tmp/ciso-assistant/

# Container logs
cd /opt/ciso-assistant && sudo docker-compose logs
```

---

## 🎯 **SUCCESS INDICATORS**

### **Expected Installation Output:**
```
✅ Installation verification completed successfully
🎉 Installation complete!
🌐 Access URL: https://<IP>:8443
```

### **Container Status:**
```bash
docker ps | grep -c "backend\|huey\|frontend\|caddy"
# Expected: 4
```

### **Application Response:**
```bash
curl -k -I https://localhost:8443
# Expected: HTTP/2 302 (redirecting to login)
```

---

**🚀 Ready to deploy! Copy the commands above and you're set!**
