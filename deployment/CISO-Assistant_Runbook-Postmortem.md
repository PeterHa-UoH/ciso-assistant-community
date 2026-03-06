
# CISO Assistant — Kiến trúc, Sự cố & Runbook (AWS EC2)

*Phiên bản tài liệu:* 2025-10-30T07:31:57Z  
*Tác giả:* ChatGPT (Atlas)  
*Mục tiêu:* Tổng hợp kiến trúc hệ thống, mô tả sự cố/khắc phục đã trải qua, và đưa ra runbook vận hành + checklist cứng hoá trước khi chụp **AMI snapshot**.

---

## 1) Tổng quan ứng dụng

- **Backend:** Django (project `ciso_assistant`), chạy qua **Gunicorn** trong Poetry venv.
- **Auth:** `django-allauth` (endpoint app: `/api/_allauth/app/v1/auth/login`) + **Token** cho API; CSRF endpoint **`/api/csrf/`**.
- **DB:** PostgreSQL (chuyển hoàn toàn khỏi SQLite).
- **Frontend:** SvelteKit, **adapter-node** (service NodeJS lắng nghe **:3030**).
- **Reverse proxy:** **Caddy** lắng nghe **:80**, route:
  - `/api/*` → `127.0.0.1:8000` (Gunicorn), **giữ nguyên header `Authorization`**.
  - Còn lại → `127.0.0.1:3030` (frontend-node).
  - (Tuỳ chọn) phục vụ `/static/*` & `/staticfiles/*` từ backend.
- **Service/Unit:** 
  - `ciso-backend.service` — gọi `/opt/ciso-assistant/start-backend.sh` (migrate, collectstatic, chạy gunicorn).
  - `ciso-frontend-node.service` — Node server SvelteKit build.
  - `caddy.service` — reverse proxy.
- **Logs chính:**
  - Gunicorn access: `/opt/ciso-assistant/logs/gunicorn-access.log`
  - Caddy: `journalctl -u caddy -f`
  - Frontend Node: `journalctl -u ciso-frontend-node -f`

---

## 2) Kiến trúc triển khai (EC2)

```
           Internet
               │
        (HTTP :80, Caddy)
               │
    ┌──────────┴──────────┐
    │                     │
 /api/*               (các route khác)
    │                     │
127.0.0.1:8000        127.0.0.1:3030
 (Gunicorn)             (Node/SvelteKit)
    │                     │
 Django                  SvelteKit app
    │
 PostgreSQL 127.0.0.1:5432
```

- **IMDSv2** dùng để lấy Public DNS/IP động khi EC2 đổi IP sau reboot (đã bật).

---

## 3) Cấu trúc & cấu hình chính

### 3.1 Backend (Django + Gunicorn)
- Virtualenv do **Poetry** tạo:  
  `/home/cisoapp/.cache/pypoetry/virtualenvs/ciso-assistant-community-*/bin/`
- Script khởi động: `/opt/ciso-assistant/start-backend.sh` (quy ước):
  1. Load `.env` → export biến môi trường.
  2. `python manage.py migrate --noinput`
  3. `python manage.py collectstatic --noinput`
  4. Chạy gunicorn (`0.0.0.0:8000`), worker = `$GUNICORN_WORKERS`.

**Unit** `/etc/systemd/system/ciso-backend.service` (rút gọn minh hoạ):
```ini
[Unit]
Description=CISO Assistant Backend (Gunicorn)
After=network.target postgresql.service

[Service]
User=cisoapp
WorkingDirectory=/opt/ciso-assistant/backend
ExecStart=/bin/bash /opt/ciso-assistant/start-backend.sh
Restart=on-failure
EnvironmentFile=-/opt/ciso-assistant/backend/.env

[Install]
WantedBy=multi-user.target
```

### 3.2 Database (PostgreSQL)
- Sử dụng user/db: `cisoapp`/`cisodb` trên `127.0.0.1:5432`.
- Đã loại bỏ hoàn toàn SQLite.
- Kiểm tra `pg_hba.conf` và `postgresql.conf` qua:
  ```bash
  sudo -u postgres psql -tAc "SHOW hba_file; SHOW config_file;"
  ```

### 3.3 Frontend (SvelteKit adapter-node)
- Build: `pnpm build` → output tại `/opt/ciso-assistant/frontend/build` (đã OK).
- Service Node: `ciso-frontend-node.service` lắng nghe `PORT=3030`.
- Nhật ký: `journalctl -u ciso-frontend-node -f`.

**Unit** `/etc/systemd/system/ciso-frontend-node.service` (minh hoạ):
```ini
[Unit]
Description=CISO Assistant Frontend (SvelteKit adapter-node)
After=network.target

[Service]
Type=simple
User=ec2-user
Group=ec2-user
WorkingDirectory=/opt/ciso-assistant/frontend
Environment=PORT=3030
ExecStart=/usr/bin/node /opt/ciso-assistant/frontend/build
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

### 3.4 Reverse Proxy (Caddy)
**Caddyfile** (đang chạy):
```caddyfile
:80 {
    encode gzip

    handle /static/* {
        root * /opt/ciso-assistant/backend
        file_server
    }
    handle /staticfiles/* {
        root * /opt/ciso-assistant/backend
        file_server
    }

    handle /api/* {
        reverse_proxy 127.0.0.1:8000 {
            header_up Host {http.request.host}
            header_up Authorization {http.request.header.Authorization}
        }
    }

    handle {
        reverse_proxy 127.0.0.1:3030
    }
}
```
> Ghi chú: Không strip prefix `/api`; Caddy mặc định forward hầu hết header, nhưng **`Authorization`** được giữ lại rõ ràng để tránh 401.

### 3.5 Biến môi trường (`/opt/ciso-assistant/backend/.env`)
```dotenv
DJANGO_SETTINGS_MODULE=ciso_assistant.settings
DEBUG=True
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False

# SECRET (ví dụ)
SECRET_KEY=drJo92mm+QjbQQSrz6AoDTZ80V9d8H9qov2KHnujgMZp9RCmzzTmE7tXENZlS4sq

# HOSTS/CSRF (HTTP)
ALLOWED_HOSTS=127.0.0.1,localhost,::1,ec2-52-77-251-156.ap-southeast-1.compute.amazonaws.com,52.77.251.156
CSRF_TRUSTED_ORIGINS=http://ec2-52-77-251-156.ap-southeast-1.compute.amazonaws.com,http://52.77.251.156
CISO_ASSISTANT_URL=http://ec2-52-77-251-156.ap-southeast-1.compute.amazonaws.com

# PostgreSQL
DB_NAME=cisodb
DB_USER=cisoapp
DB_PASSWORD=ChangeMe_Strong!
DB_HOST=127.0.0.1
DB_PORT=5432

# Gunicorn
GUNICORN_WORKERS=3
GUNICORN_TIMEOUT=100

# Static
STATIC_ROOT=/opt/ciso-assistant/backend/staticfiles
```

---

## 4) Luồng xác thực & CSRF

- Lấy **CSRF token**: `GET /api/csrf/` (200 + `Set-Cookie: csrftoken=...`).
- **Login**: `POST /api/_allauth/app/v1/auth/login` với `{email, password}` trả JSON:
  ```json
  {
    "status": 200,
    "data": { "user": {...}, "methods": [...] },
    "meta": {
      "is_authenticated": true,
      "session_token": "...",
      "access_token": "..."   // dùng cho API token auth
    }
  }
  ```
- Gọi API cần auth với header: `Authorization: Token <access_token>`
- Kiểm tra nhanh: `GET /api/user-preferences/` → **200 `{}`**.

> Các lỗi 401 trước đây do proxy **không forward header `Authorization`** hoặc dùng **PUB placeholder** sai.

---

## 5) Sự cố đã gặp & Cách khắc phục

### (A) `status=127` — `python: command not found`
- **Nguyên nhân:** service chạy dưới user `cisoapp` không có `python` trong PATH; hoặc script gọi `python` thay vì `python3`/VENV.
- **Khắc phục:** ép dùng **Poetry venv bin** (ví dụ `VENV_BIN=/home/cisoapp/.cache/pypoetry/.../bin`) và gọi:  
  `"$VENV_BIN/python" manage.py migrate`, `"$VENV_BIN/gunicorn" ...`.

### (B) `status=203/EXEC`
- **Nguyên nhân thường gặp:** `ExecStart` trỏ tới file không thực thi, sai shebang, CRLF, hoặc cần chạy qua `bash`.
- **Khắc phục:** đặt `ExecStart=/bin/bash /opt/ciso-assistant/start-backend.sh` và đảm bảo file `+x`, `UTF-8 LF`.

### (C) Vẫn dùng **SQLite**
- **Nguyên nhân:** `.env` còn `ENGINE=sqlite3` hoặc tên DB chưa map đúng key đọc trong `settings.py`.
- **Khắc phục:** chuẩn hoá biến `DB_*` và xác thực bằng `python -c ... settings.DATABASES`. Đã migrate Postgres OK.

### (D) Nginx chiếm cổng :80
- **Nguyên nhân:** Nginx đã enable trước khi dùng Caddy.
- **Khắc phục:** `systemctl disable --now nginx`; sau đó Caddy chiếm :80.

### (E) Node build **OOM**
- **Nguyên nhân:** thiếu bộ nhớ khi `pnpm build` (V8 heap).
- **Khắc phục:** (đã) tối ưu build/cấp swap (lúc đầu `/swapfile` busy), cuối cùng build **OK**.  
  *Gợi ý:* `export NODE_OPTIONS="--max-old-space-size=2048"` trước khi build nếu cần.

### (F) 401/CSRF/Redirect
- **Nguyên nhân:** 
  - Proxy không forward `Authorization`.
  - Gọi sai endpoint (`/csrf/` thay vì `/api/csrf/`).
  - Cookie/Origin cũ (chưa xoá) khi IP/DNS đổi.
- **Khắc phục:** thêm `header_up Authorization ...`; dùng đúng path; xoá site data; reload Caddy. **Đã OK** (`200 {}` qua proxy).

### (G) Đổi IP công khai → lỗi `ALLOWED_HOSTS`/CSRF
- **Nguyên nhân:** EC2 đổi IP/DNS sau reboot (Elastic IP chưa gán), `.env` chưa cập nhật.
- **Khắc phục:** cập nhật `.env` (**ALLOWED_HOSTS**, **CSRF_TRUSTED_ORIGINS**, **CISO_ASSISTANT_URL**), **restart backend**.

### (H) Script bash cắt body/http_code
- **Nguyên nhân:** xử lý chuỗi không an toàn → JSON rỗng → `JSONDecodeError`.
- **Khắc phục:** dùng `--fail-with-body` hoặc tách `code/body` an toàn như ví dụ bên dưới (Runbook).

---

## 6) Trạng thái hiện tại

- **Caddy** chạy ổn trên **:80**, cấu hình proxy đúng, có log cảnh báo “HTTP only” (do chưa bật TLS — chấp nhận ở môi trường DEV).
- **Backend** (Gunicorn) hoạt động, migrations/collectstatic ok, DB Postgres đang dùng.
- **Frontend** (Node adapter) listen **:3030**, reverse proxy hoạt động.
- **Auth flow** qua proxy: **OK**. `GET /api/user-preferences/` trả **200 `{}`** khi kèm `Authorization: Token …`.
- **CSRF endpoint**: **/api/csrf/** trả **200** + `Set-Cookie: csrftoken=…` qua proxy.

---

## 7) Runbook — lệnh kiểm tra nhanh

```bash
# 1) Lấy DNS công khai bằng IMDSv2
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token"   -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUB_DNS=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN"   http://169.254.169.254/latest/meta-data/public-hostname)
PUB="http://$PUB_DNS"
echo "PUB=$PUB"

# 2) CSRF (200 + Set-Cookie: csrftoken)
curl -si "$PUB/api/csrf/" | sed -n '1,20p'

# 3) Lấy access_token
EMAIL="admin3@example.com"; PASS="123456Abc@"
ACCESS_TOKEN=$(
  curl -sS --fail-with-body     -H 'Content-Type: application/json'     --data "{{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}}"     "$PUB/api/_allauth/app/v1/auth/login"   | python3 -c 'import sys,json; print(json.load(sys.stdin)["meta"]["access_token"])'
)
echo "ACCESS_TOKEN=${ACCESS_TOKEN:0:16}…"

# 4) Gọi API cần auth → 200 {}
curl -si -H "Authorization: Token $ACCESS_TOKEN" "$PUB/api/user-preferences/" | sed -n '1,12p'
```

---

## 8) Quy trình đổi IP công khai (sau reboot)

1. Lấy public DNS/IP mới qua **IMDSv2** (lệnh ở Runbook trên).
2. Cập nhật `/opt/ciso-assistant/backend/.env` các biến:
   - `ALLOWED_HOSTS=...,<new-dns>,<new-ip>`  
   - `CSRF_TRUSTED_ORIGINS=http://<new-dns>,http://<new-ip>` (nếu chưa bật TLS)  
   - `CISO_ASSISTANT_URL=http://<new-dns>`
3. `sudo systemctl restart ciso-backend`
4. Reload Caddy: `sudo systemctl reload caddy`
5. Xoá cookie/site data ở trình duyệt → thử lại login.

> Khuyến nghị lâu dài: dùng **Elastic IP** hoặc DNS record ổn định để khỏi phải sửa `.env` mỗi lần EC2 đổi IP.

---

## 9) Cứng hoá trước sản xuất (ngắn gọn)

- Bật **TLS** (Caddy + domain thật) ⇒ dùng HTTPS end-to-end.
- `DEBUG=False`; `CSRF_COOKIE_SECURE=True`; `SESSION_COOKIE_SECURE=True`.
- Hạn chế Node listen `127.0.0.1:3030` (chỉ proxy qua Caddy).
- Thêm WAF/Firewall (SG) chỉ mở 80/443, DB chỉ local.
- Rotate **SECRET_KEY**, DB password; dùng SSM Parameter Store/KMS.
- Logging/metrics: thêm `--access-logfile` cho Gunicorn; caddy JSON logs; rotate.
- Healthcheck endpoint / systemd watchdog (tuỳ chọn).
- Sao lưu DB (pg_dump) + AMI snapshot sau khi dọn secrets khỏi lịch sử shell.

---

## 10) Phụ lục cấu hình (mẫu)

### 10.1 `/etc/caddy/Caddyfile`
```caddyfile
:80 {
    encode gzip

    handle /static/* {
        root * /opt/ciso-assistant/backend
        file_server
    }
    handle /staticfiles/* {
        root * /opt/ciso-assistant/backend
        file_server
    }

    handle /api/* {
        reverse_proxy 127.0.0.1:8000 {
            header_up Host {http.request.host}
            header_up Authorization {http.request.header.Authorization}
        }
    }

    handle {
        reverse_proxy 127.0.0.1:3030
    }
}
```

### 10.2 `/etc/systemd/system/ciso-backend.service`
```ini
[Unit]
Description=CISO Assistant Backend (Gunicorn)
After=network.target postgresql.service

[Service]
User=cisoapp
WorkingDirectory=/opt/ciso-assistant/backend
ExecStart=/bin/bash /opt/ciso-assistant/start-backend.sh
Restart=on-failure
EnvironmentFile=-/opt/ciso-assistant/backend/.env

[Install]
WantedBy=multi-user.target
```

### 10.3 `/etc/systemd/system/ciso-frontend-node.service`
```ini
[Unit]
Description=CISO Assistant Frontend (SvelteKit adapter-node)
After=network.target

[Service]
Type=simple
User=ec2-user
Group=ec2-user
WorkingDirectory=/opt/ciso-assistant/frontend
Environment=PORT=3030
ExecStart=/usr/bin/node /opt/ciso-assistant/frontend/build
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

### 10.4 `.env` (backend) — mẫu DEV
```dotenv
DJANGO_SETTINGS_MODULE=ciso_assistant.settings
DEBUG=True
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False
SECRET_KEY=REPLACE_ME

ALLOWED_HOSTS=127.0.0.1,localhost,::1,ec2-yourhost.amazonaws.com,52.77.251.156
CSRF_TRUSTED_ORIGINS=http://ec2-yourhost.amazonaws.com,http://52.77.251.156
CISO_ASSISTANT_URL=http://ec2-yourhost.amazonaws.com

DB_NAME=cisodb
DB_USER=cisoapp
DB_PASSWORD=ChangeMe_Strong!
DB_HOST=127.0.0.1
DB_PORT=5432

GUNICORN_WORKERS=3
GUNICORN_TIMEOUT=100
STATIC_ROOT=/opt/ciso-assistant/backend/staticfiles
```

---

## 11) Tiến độ & Kết luận

- ✅ **Đổi DB → PostgreSQL**: xong, migrate OK.
- ✅ **Sửa lỗi 127 & 203**: đã khắc phục tại service + script backend.
- ✅ **Caddy thay Nginx** (tránh tranh chấp cổng 80): OK.
- ✅ **SvelteKit build**: xong, service `:3030` chạy tốt.
- ✅ **Auth + CSRF qua proxy**: xác nhận **200** (`/api/user-preferences/`).
- ✅ **Xử lý đổi IP**: cập nhật `.env` + reload, có runbook.
- 🔜 **Bật HTTPS + hardening**: đề xuất triển khai trước khi ra PROD.
- 🔜 **Gắn Elastic IP / Route53**: tránh drift IP sau reboot.

> Hệ thống hiện **ổn định ở chế độ DEV/HTTP**. Bước tiếp theo: bật **TLS**, tắt DEBUG, harden cookie, và chụp **AMI** sau khi dọn dẹp biến nhạy cảm khỏi history.
