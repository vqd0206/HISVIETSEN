# Hướng dẫn Triển khai Hệ thống Giám sát Log

Tài liệu hướng dẫn chi tiết triển khai hệ thống Log Monitoring trên các máy chủ Windows Server (IIS), Linux và macOS.

---

## Mục lục

1. [Folder Deploy Backend](#1-folder-deploy-backend)
2. [Tổng quan Hệ thống](#2-tổng-quan-hệ-thống)
3. [Yêu cầu Hệ thống](#3-yêu-cầu-hệ-thống)
4. [Triển khai MongoDB](#4-triển-khai-mongodb)
5. [Triển khai trên Windows Server với IIS](#5-triển-khai-trên-windows-server-với-iis)
6. [Triển khai trên Linux](#6-triển-khai-trên-linux)
7. [Triển khai trên macOS](#7-triển-khai-trên-macos)
8. [Cấu hình Client gửi Log](#8-cấu-hình-client-gửi-log)
9. [Cấu hình Firewall và Bảo mật](#9-cấu-hình-firewall-và-bảo-mật)
10. [Kiểm tra và Vận hành](#10-kiểm-tra-và-vận-hành)
11. [Xử lý Sự cố](#11-xử-lý-sự-cố)

---

## 1. Folder Deploy Backend

### 1.1. Vị trí Folder Deploy

**Hệ thống đã có sẵn folder backend đã được build và sẵn sàng deploy:**

```
📁 LogMonitoringAPI\bin\Release\net8.0\publish\
├── 📄 LogMonitoringAPI.exe          # File chạy chính (Windows)
├── 📄 LogMonitoringAPI.dll          # Application DLL
├── 📄 appsettings.json              # Cấu hình chính
├── 📄 appsettings.Development.json  # Cấu hình Development
├── 📄 appsettings.Production.json   # Cấu hình Production
├── 📄 web.config                    # IIS configuration
├── 📁 wwwroot\                      # Web Dashboard (static files)
│   ├── index.html                   # Dashboard UI
│   └── ...
└── 📄 *.dll                         # Dependencies (MongoDB, Serilog, etc.)
```

### 1.2. Nội dung Folder Deploy

Folder này chứa:
- ✅ **Application compiled**: Không cần build lại
- ✅ **All dependencies**: Tất cả DLL cần thiết đã có
- ✅ **Configuration files**: appsettings.json đã cấu hình sẵn
- ✅ **Web Dashboard**: Giao diện web đã sẵn sàng
- ✅ **IIS config**: web.config cho IIS deployment

### 1.3. Quick Deployment Steps

**Không cần build từ source code! Chỉ cần:**

1. **Copy folder publish** lên server đích
2. **Cài đặt .NET 8.0 Runtime** trên server (không cần SDK)
3. **Cài đặt MongoDB**
4. **Chỉnh sửa appsettings.json** (MongoDB connection string)
5. **Chạy application** hoặc setup IIS/systemd

### 1.4. Chuẩn bị Deploy

**Tạo package deploy (nếu cần transfer sang server khác):**

```powershell
# Windows PowerShell
# Tạo file ZIP để dễ transfer
Compress-Archive -Path "LogMonitoringAPI\bin\Release\net8.0\publish\*" `
                 -DestinationPath "LogMonitoring-Deploy-$(Get-Date -Format 'yyyyMMdd').zip" `
                 -Force

# File zip được tạo: LogMonitoring-Deploy-20251104.zip
# Kích thước: ~10-15 MB
# Transfer file này lên server qua RDP, FTP, SCP, hoặc USB
```

```bash
# Linux/Mac
cd "LogMonitoringAPI/bin/Release/net8.0/publish"
tar -czf LogMonitoring-Deploy-$(date +%Y%m%d).tar.gz *

# File được tạo: LogMonitoring-Deploy-20251104.tar.gz
# Transfer file này lên server
```

**Các cách transfer lên server:**
- 📋 **Copy/Paste**: Qua Remote Desktop
- 📦 **FTP/SFTP**: FileZilla, WinSCP
- 🔒 **SCP**: Secure copy qua SSH
- 💾 **USB Drive**: Copy trực tiếp
- 🌐 **Shared Folder**: Windows network share
- ☁️ **Cloud Storage**: Google Drive, OneDrive (tạm thời)

---

## 2. Tổng quan Hệ thống

### Kiến trúc

```
┌─────────────────────────────────────────────────────────┐
│                   CÁC ỨNG DỤNG CLIENT                    │
│  (Windows/Linux Apps với log4net + Seq.Client.Log4Net)  │
└───────────────────┬─────────────────────────────────────┘
                    │
                    │ HTTP/HTTPS POST
                    │ CLEF Format (Compact Log Event Format)
                    │
                    ▼
┌─────────────────────────────────────────────────────────┐
│             LOG MONITORING API SERVER                    │
│                 (ASP.NET Core 8.0)                       │
│  ┌─────────────────────────────────────────────────┐   │
│  │  API Endpoint: POST /api/events/raw             │   │
│  │  - Nhận log ở format CLEF                       │   │
│  │  - Phân tích và lưu vào MongoDB                 │   │
│  │  - Tự động đăng ký application code             │   │
│  └─────────────────────────────────────────────────┘   │
│  ┌─────────────────────────────────────────────────┐   │
│  │  Query API: POST /api/logs/search               │   │
│  │  - Tìm kiếm và lọc logs                         │   │
│  │  - Thống kê và báo cáo                          │   │
│  └─────────────────────────────────────────────────┘   │
│  ┌─────────────────────────────────────────────────┐   │
│  │  Web Dashboard: /index.html                     │   │
│  │  - Giao diện web hiển thị logs                  │   │
│  │  - Auto-refresh mỗi 5 giây                      │   │
│  └─────────────────────────────────────────────────┘   │
└───────────────────┬─────────────────────────────────────┘
                    │
                    │ MongoDB Driver (TCP Port 27017)
                    │
                    ▼
┌─────────────────────────────────────────────────────────┐
│                   MONGODB DATABASE                       │
│  ┌─────────────────────────────────────────────────┐   │
│  │  Collection: Logs                                │   │
│  │  - Lưu trữ log events với indexes               │   │
│  │  - Retention policy (xóa log cũ tự động)        │   │
│  └─────────────────────────────────────────────────┘   │
│  ┌─────────────────────────────────────────────────┐   │
│  │  Collection: Applications                        │   │
│  │  - Danh sách các ứng dụng đã đăng ký           │   │
│  └─────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────┘
```

### Đặc điểm chính

- **Tương thích 100% với Seq**: Sử dụng CLEF format, tích hợp dễ dàng với log4net
- **API Endpoint chính**: `POST /api/events/raw` - Nhận log từ client
- **Web Dashboard**: Giao diện trực quan để xem và tìm kiếm log
- **Tự động phân loại**: Tự động nhận diện application code từ client
- **Retention Policy**: Tự động xóa log cũ theo cấu hình
- **Performance**: Indexing tối ưu cho tìm kiếm nhanh

---

## 3. Yêu cầu Hệ thống

### Server (Log Monitoring API)

| Thành phần | Yêu cầu tối thiểu | Khuyến nghị |
|------------|-------------------|-------------|
| **OS** | Windows Server 2016+, Ubuntu 20.04+, CentOS 8+, macOS 11+ | Windows Server 2022, Ubuntu 22.04 LTS |
| **CPU** | 2 cores | 4+ cores |
| **RAM** | 4 GB | 8+ GB |
| **Disk** | 20 GB | 100+ GB SSD |
| **Network** | 100 Mbps | 1 Gbps |

### Phần mềm

| Phần mềm | Version | Ghi chú |
|----------|---------|---------|
| **.NET Runtime** | 8.0+ | [Download](https://dotnet.microsoft.com/download/dotnet/8.0) |
| **MongoDB** | 4.0+ | [Download](https://www.mongodb.com/try/download/community) |
| **IIS** (Windows) | 10.0+ | Chỉ khi deploy trên IIS |
| **nginx** (Linux) | 1.18+ | Optional - reverse proxy |

### Client (Ứng dụng gửi log)

- .NET Framework 4.6.1+ hoặc .NET Core/5+/6+/7+/8+
- NuGet packages:
  - `log4net` (version 2.0.17+)
  - `Seq.Client.Log4Net` (latest)

---

## 4. Triển khai MongoDB

MongoDB là cơ sở dữ liệu lưu trữ log. Cần cài đặt trước khi triển khai API server.

### 4.1. Cài đặt MongoDB trên Windows

**Bước 1: Download MongoDB**
```powershell
# Download từ: https://www.mongodb.com/try/download/community
# Chọn: Windows x64, MSI Installer
```

**Bước 2: Cài đặt**
```powershell
# Chạy installer với quyền Administrator
# Chọn "Complete" installation
# Tick "Install MongoDB as a Service"
# Tick "Install MongoDB Compass" (GUI tool)
```

**Bước 3: Khởi động MongoDB**
```powershell
# MongoDB tự động chạy như Windows Service
net start MongoDB

# Hoặc khởi động thủ công
"C:\Program Files\MongoDB\Server\7.0\bin\mongod.exe" --dbpath "C:\data\db"
```

**Bước 4: Kiểm tra**
```powershell
# Kết nối với mongosh
"C:\Program Files\MongoDB\Server\7.0\bin\mongosh.exe"

# Trong mongo shell
> show dbs
> exit
```

### 4.2. Cài đặt MongoDB trên Ubuntu/Debian

**Bước 1: Import GPG key**
```bash
curl -fsSL https://pgp.mongodb.com/server-7.0.asc | \
  sudo gpg -o /usr/share/keyrings/mongodb-server-7.0.gpg --dearmor
```

**Bước 2: Thêm MongoDB repository**
```bash
# Ubuntu 22.04
echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" | \
  sudo tee /etc/apt/sources.list.d/mongodb-org-7.0.list

# Ubuntu 20.04
echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu focal/mongodb-org/7.0 multiverse" | \
  sudo tee /etc/apt/sources.list.d/mongodb-org-7.0.list
```

**Bước 3: Cài đặt MongoDB**
```bash
sudo apt-get update
sudo apt-get install -y mongodb-org
```

**Bước 4: Khởi động MongoDB**
```bash
# Start MongoDB
sudo systemctl start mongod

# Enable auto-start on boot
sudo systemctl enable mongod

# Kiểm tra status
sudo systemctl status mongod
```

**Bước 5: Kiểm tra**
```bash
mongosh

# Trong mongo shell
> show dbs
> exit
```

### 4.3. Cài đặt MongoDB trên CentOS/RHEL

**Bước 1: Tạo repository file**
```bash
sudo tee /etc/yum.repos.d/mongodb-org-7.0.repo << EOF
[mongodb-org-7.0]
name=MongoDB Repository
baseurl=https://repo.mongodb.org/yum/redhat/\$releasever/mongodb-org/7.0/x86_64/
gpgcheck=1
enabled=1
gpgkey=https://pgp.mongodb.com/server-7.0.asc
EOF
```

**Bước 2: Cài đặt**
```bash
sudo yum install -y mongodb-org
```

**Bước 3: Khởi động**
```bash
sudo systemctl start mongod
sudo systemctl enable mongod
sudo systemctl status mongod
```

### 4.4. Cài đặt MongoDB trên macOS

**Bước 1: Cài đặt Homebrew (nếu chưa có)**
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

**Bước 2: Cài đặt MongoDB**
```bash
brew tap mongodb/brew
brew install mongodb-community@7.0
```

**Bước 3: Khởi động MongoDB**
```bash
# Start MongoDB service
brew services start mongodb-community@7.0

# Hoặc chạy trực tiếp
mongod --config /usr/local/etc/mongod.conf
```

**Bước 4: Kiểm tra**
```bash
mongosh
```

### 4.5. Cấu hình MongoDB cho Production

**LƯU Ý QUAN TRỌNG: Database và Collections tự động được tạo**

Backend API sẽ **TỰ ĐỘNG TẠO** các thành phần sau khi khởi động lần đầu:
- ✅ Database: `LogMonitoring`
- ✅ Collection: `Logs` (lưu trữ log entries)
- ✅ Collection: `Applications` (lưu trữ thông tin ứng dụng)
- ✅ Indexes cho performance:
  - Timestamp index (descending) - sắp xếp theo thời gian
  - Text search index - tìm kiếm full-text
  - Level index - filter theo log level
  - Application index - filter theo mã ứng dụng

**Bạn KHÔNG CẦN tạo database, collections, hoặc indexes thủ công!**

---

**Tạo user authentication (Optional nhưng khuyến nghị cho Production)**

Nếu muốn bật authentication cho MongoDB:

```javascript
mongosh

// Tạo admin user
use admin
db.createUser({
  user: "admin",
  pwd: "YourStrongPassword123!",
  roles: [ { role: "userAdminAnyDatabase", db: "admin" } ]
})

// Tạo user cho Log Monitoring (backend sẽ dùng user này)
use LogMonitoring
db.createUser({
  user: "logmonitor",
  pwd: "LogMonitorPassword456!",
  roles: [
    { role: "readWrite", db: "LogMonitoring" }
  ]
})

exit
```

**Sau khi tạo user, cập nhật connection string trong `appsettings.json`:**
```json
{
  "MongoDbSettings": {
    "ConnectionString": "mongodb://logmonitor:LogMonitorPassword456!@192.168.1.201:27017",
    "DatabaseName": "LogMonitoring",
    "LogCollectionName": "Logs",
    "ApplicationCollectionName": "Applications"
  }
}
```

**Cấu hình MongoDB để accept remote connections**

Chỉnh sửa file cấu hình:
- **Windows**: `C:\Program Files\MongoDB\Server\7.0\bin\mongod.cfg`
- **Linux**: `/etc/mongod.conf`
- **macOS**: `/usr/local/etc/mongod.conf`

```yaml
# network interfaces
net:
  port: 27017
  bindIp: 0.0.0.0  # Lắng nghe trên tất cả interfaces (cẩn thận với security!)
  # bindIp: 127.0.0.1,192.168.1.201  # Khuyến nghị: chỉ định IPs cụ thể

# security
security:
  authorization: enabled  # Bật authentication
```

**Restart MongoDB sau khi thay đổi cấu hình**
```bash
# Windows
net stop MongoDB
net start MongoDB

# Linux
sudo systemctl restart mongod

# macOS
brew services restart mongodb-community@7.0
```

---

## 5. Triển khai trên Windows Server với IIS

### 5.1. Chuẩn bị

**Bước 1: Cài đặt IIS và .NET Hosting Bundle**

```powershell
# Mở PowerShell với quyền Administrator

# Cài đặt IIS
Install-WindowsFeature -name Web-Server -IncludeManagementTools

# Download và cài đặt .NET 8.0 Hosting Bundle
# Link: https://dotnet.microsoft.com/download/dotnet/8.0
# File: dotnet-hosting-8.0.x-win.exe
# Chạy installer và restart IIS sau khi cài

iisreset
```

**Bước 2: Kiểm tra .NET Runtime**
```powershell
dotnet --list-runtimes
# Phải thấy: Microsoft.AspNetCore.App 8.0.x
```

### 5.2. Copy Application từ Folder Deploy

**Hệ thống đã có folder deploy backend sẵn, không cần build từ source code.**

```powershell
# Folder deploy sẵn có tại:
# LogMonitoringAPI\bin\Release\net8.0\publish

# Copy toàn bộ folder deploy lên server
# Cách 1: Copy trực tiếp trên server
Copy-Item -Path "I:\GitlabCloud\Log monitoring\Log\LogMonitoringAPI\bin\Release\net8.0\publish\*" `
          -Destination "C:\inetpub\LogMonitoring" `
          -Recurse -Force

# Cách 2: Copy từ máy khác qua mạng
# Từ máy có source code, copy folder publish lên server
# Ví dụ: Copy vào shared folder hoặc dùng Remote Desktop
```

**Nếu triển khai từ máy khác:**
```powershell
# Trên máy có source code, zip folder publish
Compress-Archive -Path "I:\GitlabCloud\Log monitoring\Log\LogMonitoringAPI\bin\Release\net8.0\publish\*" `
                 -DestinationPath "LogMonitoring-Deploy.zip"

# Transfer file zip lên server (qua RDP, FTP, hoặc shared folder)

# Trên server, giải nén
Expand-Archive -Path "LogMonitoring-Deploy.zip" -DestinationPath "C:\inetpub\LogMonitoring"
```

### 5.3. Cấu hình appsettings

Chỉnh sửa file `C:\inetpub\LogMonitoring\appsettings.json`:

```json
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning",
      "LogMonitoringAPI": "Information"
    }
  },
  "AllowedHosts": "*",
  "MongoDbSettings": {
    "ConnectionString": "mongodb://logmonitor:LogMonitorPassword456!@localhost:27017",
    "DatabaseName": "LogMonitoring",
    "LogCollectionName": "Logs",
    "ApplicationCollectionName": "Applications"
  },
  "LogRetentionSettings": {
    "Enabled": true,
    "RetentionDays": 30,
    "CleanupIntervalMinutes": 1440,
    "BatchSize": 1000,
    "CleanupHour": 2
  }
}
```

**Tạo file appsettings.Production.json** (override cho production):
```json
{
  "Logging": {
    "LogLevel": {
      "Default": "Warning",
      "LogMonitoringAPI": "Information"
    }
  },
  "MongoDbSettings": {
    "ConnectionString": "mongodb://logmonitor:LogMonitorPassword456!@192.168.1.201:27017"
  }
}
```

### 5.4. Tạo Application Pool

**Cách 1: Sử dụng IIS Manager (GUI - Khuyến nghị cho người mới)**

**Bước 1: Mở IIS Manager**
```
Start Menu → Gõ "IIS" → Chọn "Internet Information Services (IIS) Manager"
```

**Bước 2: Tạo Application Pool mới**
1. Trong cây bên trái, click vào tên server (thường là tên máy tính)
2. Double-click vào **"Application Pools"**
3. Bên phải, click **"Add Application Pool..."**
4. Trong dialog hiện ra:
   - **Name**: `LogMonitoringPool`
   - **.NET CLR version**: `No Managed Code` (quan trọng!)
   - **Managed pipeline mode**: `Integrated`
   - Tick **"Start application pool immediately"**
5. Click **OK**

**Bước 3: Cấu hình Application Pool**
1. Click vào **"LogMonitoringPool"** vừa tạo
2. Bên phải, click **"Advanced Settings..."**
3. Cấu hình các settings sau:

   **General:**
   - `.NET CLR Version`: `No Managed Code`
   - `Enable 32-Bit Applications`: `False`
   - `Managed Pipeline Mode`: `Integrated`
   - `Queue Length`: `1000`
   - `Start Mode`: `AlwaysRunning` (nếu có)

   **Process Model:**
   - `Identity`: `ApplicationPoolIdentity`
   - `Idle Time-out (minutes)`: `20`
   - `Load User Profile`: `True`
   - `Maximum Worker Processes`: `1` (hoặc nhiều hơn cho load balancing)

   **Recycling:**
   - `Regular Time Interval (minutes)`: `0` (disable auto-restart theo thời gian)
   - `Specific Times`: (để trống)

   **Rapid-Fail Protection:**
   - `Enabled`: `True`
   - `Failure Interval (minutes)`: `5`
   - `Maximum Failures`: `5`

4. Click **OK** để lưu

**Cách 2: Sử dụng PowerShell**

```powershell
# Import WebAdministration module
Import-Module WebAdministration

# Tạo Application Pool
New-WebAppPool -Name "LogMonitoringPool"

# Cấu hình Application Pool
Set-ItemProperty IIS:\AppPools\LogMonitoringPool -name "managedRuntimeVersion" -value ""
Set-ItemProperty IIS:\AppPools\LogMonitoringPool -name "enable32BitAppOnWin64" -value $false
Set-ItemProperty IIS:\AppPools\LogMonitoringPool -name "processModel.identityType" -value "ApplicationPoolIdentity"

# Tăng timeout cho long-running requests
Set-ItemProperty IIS:\AppPools\LogMonitoringPool -name "processModel.idleTimeout" -value ([TimeSpan]::FromMinutes(20))
Set-ItemProperty IIS:\AppPools\LogMonitoringPool -name "recycling.periodicRestart.time" -value ([TimeSpan]::FromMinutes(0))
```

### 5.5. Tạo IIS Website/Application

**Option A: Tạo Website mới (Khuyến nghị)**

**Cách 1: Sử dụng IIS Manager (GUI)**

**Bước 1: Tạo Website**
1. Trong IIS Manager, right-click vào **"Sites"** (bên trái)
2. Chọn **"Add Website..."**
3. Điền thông tin:
   - **Site name**: `LogMonitoring`
   - **Application pool**: Click **"Select..."** → Chọn `LogMonitoringPool`
   - **Physical path**: Click **"..."** → Chọn `C:\inetpub\LogMonitoring`

   **Binding:**
   - **Type**: `http`
   - **IP address**: `All Unassigned` (hoặc chọn IP cụ thể)
   - **Port**: `8103`
   - **Host name**: (để trống nếu không dùng domain)

4. Click **OK**

**Bước 2: Kiểm tra Website**
1. Trong **"Sites"**, click vào **"LogMonitoring"**
2. Bên phải, click **"Browse *:8103 (http)"** để test
3. Nếu website chưa start, right-click → **"Manage Website"** → **"Start"**

**Cách 2: Sử dụng PowerShell**
```powershell
# Tạo website trên port 8103
New-IISSite -Name "LogMonitoring" -PhysicalPath "C:\inetpub\LogMonitoring" -BindingInformation "*:8103:"

# Gán Application Pool
Set-ItemProperty IIS:\Sites\LogMonitoring -name applicationPool -value LogMonitoringPool

# Start website
Start-IISSite -Name "LogMonitoring"
```

---

**Option B: Tạo Application dưới Default Web Site**

**Cách 1: Sử dụng IIS Manager (GUI)**

**Bước 1: Tạo Application**
1. Trong IIS Manager, expand **"Sites"** → Expand **"Default Web Site"**
2. Right-click vào **"Default Web Site"**
3. Chọn **"Add Application..."**
4. Điền thông tin:
   - **Alias**: `logmonitoring` (sẽ là part of URL)
   - **Application pool**: Chọn `LogMonitoringPool`
   - **Physical path**: `C:\inetpub\LogMonitoring`
5. Click **OK**

**Bước 2: Test Application**
- URL sẽ là: `http://server/logmonitoring`
- Hoặc `http://localhost/logmonitoring` (nếu test local)

**Cách 2: Sử dụng PowerShell**
```powershell
# Tạo application
New-WebApplication -Name "logmonitoring" -Site "Default Web Site" -PhysicalPath "C:\inetpub\LogMonitoring" -ApplicationPool "LogMonitoringPool"

# URL sẽ là: http://server/logmonitoring
```

**So sánh Option A vs Option B:**
| Tiêu chí | Option A (Website riêng) | Option B (Application) |
|----------|-------------------------|------------------------|
| **URL** | `http://server:8103` | `http://server/logmonitoring` |
| **Port** | Custom port (8103) | Port 80 (default) |
| **Firewall** | Cần mở port 8103 | Port 80 đã mở sẵn |
| **Isolation** | Hoàn toàn độc lập | Dùng chung Default Web Site |
| **Khuyến nghị** | Production, dedicated server | Development, shared server |

### 5.6. Cấu hình Permissions

**Cách 1: Sử dụng Windows Explorer (GUI - Dễ nhất)**

**Bước 1: Mở Properties của folder**
1. Mở Windows Explorer
2. Navigate đến `C:\inetpub\LogMonitoring`
3. Right-click vào folder **"LogMonitoring"** → **"Properties"**
4. Chọn tab **"Security"**

**Bước 2: Thêm quyền cho Application Pool**
1. Click nút **"Edit..."**
2. Click **"Add..."**
3. Trong dialog "Select Users or Groups":
   - Click **"Locations..."** → Chọn tên máy local (không phải domain)
   - Trong "Enter the object names", nhập: `IIS AppPool\LogMonitoringPool`
   - Click **"Check Names"** (tên sẽ được gạch chân)
   - Click **OK**
4. Trong danh sách Permissions:
   - Chọn user **"IIS AppPool\LogMonitoringPool"** vừa thêm
   - Tick **"Full control"** (hoặc ít nhất: Read, Write, Modify)
   - Tick **"Apply these permissions to..."**: `This folder, subfolders and files`
5. Click **OK** → **OK**

**Bước 3: Tạo thư mục Logs**
1. Trong `C:\inetpub\LogMonitoring`, tạo folder mới tên **"Logs"**
2. Quyền sẽ tự động kế thừa từ folder cha

**Bước 4: Verify Permissions**
1. Right-click folder **"Logs"** → **"Properties"** → Tab **"Security"**
2. Kiểm tra **"IIS AppPool\LogMonitoringPool"** có quyền **"Modify"** hoặc **"Full control"**

**Cách 2: Sử dụng PowerShell**

```powershell
# Cấp quyền cho Application Pool Identity đọc/ghi thư mục
$acl = Get-Acl "C:\inetpub\LogMonitoring"
$identity = "IIS AppPool\LogMonitoringPool"
$fileSystemRights = [System.Security.AccessControl.FileSystemRights]::FullControl
$inheritanceFlags = [System.Security.AccessControl.InheritanceFlags]"ContainerInherit, ObjectInherit"
$propagationFlags = [System.Security.AccessControl.PropagationFlags]::None
$accessControlType = [System.Security.AccessControl.AccessControlType]::Allow

$fileSystemAccessRule = New-Object System.Security.AccessControl.FileSystemAccessRule($identity, $fileSystemRights, $inheritanceFlags, $propagationFlags, $accessControlType)

$acl.SetAccessRule($fileSystemAccessRule)
Set-Acl "C:\inetpub\LogMonitoring" $acl

# Tạo thư mục Logs nếu chưa có
New-Item -Path "C:\inetpub\LogMonitoring\Logs" -ItemType Directory -Force
```

**Cách 3: Sử dụng icacls (Command line)**

```cmd
REM Cấp quyền Full Control cho Application Pool
icacls "C:\inetpub\LogMonitoring" /grant "IIS AppPool\LogMonitoringPool:(OI)(CI)F" /T

REM Tạo thư mục Logs
mkdir "C:\inetpub\LogMonitoring\Logs"
```

**Giải thích quyền:**
- **(OI)** = Object Inherit - Files inherit permissions
- **(CI)** = Container Inherit - Folders inherit permissions
- **F** = Full Control
- **/T** = Apply recursively to subfolders and files

### 5.7. Cấu hình Firewall

**Cách 1: Sử dụng Windows Firewall GUI**

**Bước 1: Mở Windows Defender Firewall**
```
Start Menu → Gõ "Windows Defender Firewall with Advanced Security"
Hoặc: Run → wf.msc
```

**Bước 2: Tạo Inbound Rule cho HTTP (Port 8103)**
1. Bên trái, click **"Inbound Rules"**
2. Bên phải, click **"New Rule..."**
3. **Rule Type**: Chọn **"Port"** → Next
4. **Protocol and Ports**:
   - Protocol: **TCP**
   - Specific local ports: `8103`
   - Next
5. **Action**: Chọn **"Allow the connection"** → Next
6. **Profile**: Tick cả 3 (Domain, Private, Public) hoặc chỉ cần:
   - **Domain** (nếu trong mạng công ty)
   - **Private** (nếu mạng riêng)
   - Next
7. **Name**:
   - Name: `Log Monitoring API HTTP`
   - Description: `Allow HTTP traffic for Log Monitoring API on port 8103`
   - Finish

**Bước 3: Tạo Inbound Rule cho HTTPS (Port 8104) - Optional**
- Lặp lại các bước trên với:
  - Port: `8104`
  - Name: `Log Monitoring API HTTPS`

**Bước 4: Verify Rules**
1. Trong **"Inbound Rules"**, tìm rule **"Log Monitoring API HTTP"**
2. Status phải là **"Enabled"** (có dấu tick xanh)
3. Double-click vào rule để xem chi tiết

**Cách 2: Sử dụng PowerShell**

```powershell
# Mở port 8103 cho HTTP
New-NetFirewallRule -DisplayName "Log Monitoring API HTTP" `
                    -Direction Inbound `
                    -Action Allow `
                    -Protocol TCP `
                    -LocalPort 8103 `
                    -Profile Any `
                    -Enabled True

# Mở port 8104 cho HTTPS (nếu có)
New-NetFirewallRule -DisplayName "Log Monitoring API HTTPS" `
                    -Direction Inbound `
                    -Action Allow `
                    -Protocol TCP `
                    -LocalPort 8104 `
                    -Profile Any `
                    -Enabled True

# Verify rules
Get-NetFirewallRule -DisplayName "Log Monitoring API*" | Format-Table DisplayName, Enabled, Direction, Action
```

**Cách 3: Sử dụng Command Prompt (netsh)**

```cmd
REM Mở port 8103
netsh advfirewall firewall add rule name="Log Monitoring API HTTP" dir=in action=allow protocol=TCP localport=8103

REM Mở port 8104
netsh advfirewall firewall add rule name="Log Monitoring API HTTPS" dir=in action=allow protocol=TCP localport=8104

REM Kiểm tra rules
netsh advfirewall firewall show rule name="Log Monitoring API HTTP"
```

**Test Firewall:**
```powershell
# Từ máy khác trong mạng, test kết nối
Test-NetConnection -ComputerName <server-ip> -Port 8103

# Hoặc dùng telnet
telnet <server-ip> 8103
```

### 5.8. Cấu hình HTTPS (Khuyến nghị)

**Bước 1: Lấy SSL Certificate**

**Option 1: Self-Signed Certificate (Chỉ dùng Development/Test)**

**Sử dụng IIS Manager:**
1. Trong IIS Manager, click vào **tên server** (root level)
2. Double-click **"Server Certificates"**
3. Bên phải, click **"Create Self-Signed Certificate..."**
4. Điền:
   - **Specify a friendly name**: `LogMonitoring SSL`
   - **Certificate store**: `Personal`
5. Click **OK**

**Sử dụng PowerShell:**
```powershell
# Tạo self-signed certificate
New-SelfSignedCertificate -DnsName "logmonitoring.local", "localhost" `
                          -CertStoreLocation "Cert:\LocalMachine\My" `
                          -FriendlyName "LogMonitoring SSL" `
                          -NotAfter (Get-Date).AddYears(5)
```

**Option 2: Let's Encrypt Certificate (Free - Production)**
- Download và cài đặt: https://certifytheweb.com/
- Tool này tự động tạo và renew certificate
- Yêu cầu: Domain name public và port 80 accessible

**Option 3: Mua Certificate từ nhà cung cấp**
- Namecheap, GoDaddy, DigiCert, etc.
- Nhận file .pfx hoặc .cer + private key

**Bước 2: Import Certificate vào Windows (Nếu có file .pfx)**

**Sử dụng IIS Manager:**
1. Trong IIS Manager, click vào **tên server**
2. Double-click **"Server Certificates"**
3. Bên phải, click **"Import..."**
4. Browse đến file **.pfx**
5. Nhập **password** của certificate
6. Certificate store: **Personal**
7. Click **OK**

**Sử dụng PowerShell:**
```powershell
# Import PFX certificate
$pfxPath = "C:\certs\logmonitoring.pfx"
$pfxPassword = ConvertTo-SecureString -String "YourPassword" -Force -AsPlainText
Import-PfxCertificate -FilePath $pfxPath -CertStoreLocation Cert:\LocalMachine\My -Password $pfxPassword
```

**Bước 3: Bind Certificate vào Website**

**Cách 1: Sử dụng IIS Manager (Khuyến nghị)**

**Thêm HTTPS Binding:**
1. Trong IIS Manager, expand **"Sites"** → Click vào **"LogMonitoring"**
2. Bên phải, click **"Bindings..."**
3. Click **"Add..."**
4. Điền thông tin:
   - **Type**: `https`
   - **IP address**: `All Unassigned` (hoặc chọn IP cụ thể)
   - **Port**: `8104`
   - **SSL certificate**: Chọn certificate vừa import (ví dụ: `LogMonitoring SSL`)
   - **Host name**: (để trống hoặc nhập domain name)
5. Click **OK** → **Close**

**Kiểm tra:**
1. Trong **"Bindings"** window, bạn sẽ thấy 2 bindings:
   - `http *:8103`
   - `https *:8104`

**Cách 2: Sử dụng PowerShell**

```powershell
# Lấy thumbprint của certificate
$cert = Get-ChildItem -Path Cert:\LocalMachine\My | Where-Object {$_.Subject -like "*logmonitoring*"}
$thumbprint = $cert.Thumbprint

# Tạo HTTPS binding
New-WebBinding -Name "LogMonitoring" -Protocol https -Port 8104 -IPAddress "*"

# Gán certificate (dùng thumbprint)
$binding = Get-WebBinding -Name "LogMonitoring" -Protocol https
$binding.AddSslCertificate($thumbprint, "My")
```

**Cách 3: Sử dụng netsh (Alternative)**

```cmd
REM Lấy certificate thumbprint từ MMC hoặc PowerShell trước
REM Ví dụ thumbprint: A1B2C3D4E5F6G7H8I9J0K1L2M3N4O5P6Q7R8S9T0

netsh http add sslcert ipport=0.0.0.0:8104 certhash=A1B2C3D4E5F6G7H8I9J0K1L2M3N4O5P6Q7R8S9T0 appid={12345678-1234-1234-1234-123456789012}
```

**Bước 4: Update Firewall cho HTTPS**
- Đã làm ở bước 5.7: Mở port 8104

**Bước 5: Test HTTPS**
```powershell
# Test từ server
Invoke-WebRequest -Uri "https://localhost:8104/api" -UseBasicParsing

# Hoặc mở browser
Start-Process "https://localhost:8104"
```

**Lưu ý với Self-Signed Certificate:**
- Browser sẽ cảnh báo "Not Secure" hoặc "Your connection is not private"
- Click **"Advanced"** → **"Proceed to localhost"**
- Đây là bình thường với self-signed cert
- Chỉ dùng cho development/test!

**Force HTTPS (Optional):**

Để redirect HTTP → HTTPS, thêm URL Rewrite rule:
1. Install **URL Rewrite module**: https://www.iis.net/downloads/microsoft/url-rewrite
2. Trong IIS Manager, click site **"LogMonitoring"**
3. Double-click **"URL Rewrite"**
4. Click **"Add Rule(s)..."** → **"Blank rule"**
5. Name: `HTTP to HTTPS redirect`
6. Pattern: `(.*)`
7. Conditions: Add condition
   - Input: `{HTTPS}`
   - Pattern: `^OFF$`
8. Action:
   - Type: `Redirect`
   - URL: `https://{HTTP_HOST}/{R:1}`
   - Redirect type: `Permanent (301)`
9. Click **Apply**

### 5.9. Kiểm tra Deployment

**Cách 1: Sử dụng IIS Manager (GUI)**

**Bước 1: Kiểm tra Application Pool**
1. Trong IIS Manager, click **"Application Pools"**
2. Tìm **"LogMonitoringPool"**
3. Kiểm tra **"State"** column:
   - ✅ **Started** (màu xanh) = OK
   - ❌ **Stopped** (màu đỏ) = Có vấn đề
4. Nếu Stopped, right-click → **"Start"**
5. Nếu không start được, right-click → **"View Applications"** để xem error

**Bước 2: Kiểm tra Website Status**
1. Expand **"Sites"**
2. Click vào **"LogMonitoring"**
3. Bên phải, xem:
   - **Status**: Phải là **"Started"**
   - **Bindings**: Hiển thị `http *:8103` (và `https *:8104` nếu có)
4. Nếu Stopped, click **"Start"** bên phải

**Bước 3: Browse Website**
1. Click vào site **"LogMonitoring"**
2. Bên phải, click **"Browse *:8103 (http)"**
3. Browser sẽ mở và hiển thị dashboard
4. Nếu thấy error 500 hoặc 503:
   - Check Application Pool status
   - Check file permissions
   - Xem logs trong `C:\inetpub\LogMonitoring\Logs`

**Bước 4: Xem Application Logs**

**Trong IIS Manager:**
1. Click site **"LogMonitoring"**
2. Double-click **"Failed Request Tracing"** (nếu đã enable)
3. Hoặc check Event Viewer:
   - `Start` → `Event Viewer`
   - `Windows Logs` → `Application`
   - Filter: Source = `IIS AspNetCore Module`

**Trong File Explorer:**
1. Navigate: `C:\inetpub\LogMonitoring\Logs`
2. Mở file log mới nhất: `log-20251104.txt`
3. Xem error messages (nếu có)

**Bước 5: Test API Endpoint**

**Dùng Browser:**
- Mở: `http://localhost:8103/api`
- Nên thấy response JSON với server info
- Mở: `http://localhost:8103/swagger`
- Nên thấy Swagger UI

**Dùng PowerShell:**
```powershell
# Test health endpoint
Invoke-RestMethod -Uri "http://localhost:8103/api"

# Test stats endpoint
Invoke-RestMethod -Uri "http://localhost:8103/api/logs/stats"
```

**Cách 2: Sử dụng PowerShell**

```powershell
# Kiểm tra Application Pool đang chạy
Get-WebAppPoolState -Name "LogMonitoringPool"
# Expected: Started

# Kiểm tra Website đang chạy
Get-Website | Where-Object {$_.Name -eq "LogMonitoring"}
# Expected: State = Started

# Test API endpoint
Invoke-WebRequest -Uri "http://localhost:8103/api" -UseBasicParsing

# Xem logs nếu có lỗi
Get-Content "C:\inetpub\LogMonitoring\Logs\log-$(Get-Date -Format 'yyyyMMdd').txt" -Tail 50
```

**Cách 3: Sử dụng Command Prompt**

```cmd
REM Test kết nối port
netstat -an | findstr :8103

REM Test API với curl (nếu có)
curl http://localhost:8103/api

REM Check process
tasklist | findstr w3wp
```

**Common Issues:**

| Triệu chứng | Nguyên nhân | Giải pháp |
|-------------|-------------|-----------|
| **503 Service Unavailable** | App Pool stopped | Start Application Pool trong IIS |
| **500 Internal Server Error** | App lỗi | Check logs trong `Logs` folder |
| **404 Not Found** | Sai binding/path | Verify bindings và Physical Path |
| **Connection refused** | Firewall block | Check firewall rules (5.7) |
| **Access Denied** | Permissions sai | Check folder permissions (5.6) |

### 5.10. Restart và Test

**Cách 1: Sử dụng IIS Manager (GUI)**

**Restart Application Pool (Khuyến nghị):**
1. Trong IIS Manager, click **"Application Pools"**
2. Right-click vào **"LogMonitoringPool"**
3. Chọn:
   - **"Stop"** → Đợi stopped → **"Start"**
   - Hoặc **"Recycle"** (restart nhanh hơn, ít downtime)

**Restart Website:**
1. Expand **"Sites"**
2. Right-click vào **"LogMonitoring"**
3. Chọn **"Manage Website"** → **"Restart"**

**Restart toàn bộ IIS (Nếu cần):**
1. Right-click vào **tên server** (root)
2. Chọn **"Stop"** → Đợi → **"Start"**

**Hoặc dùng Command:**
- `Start Menu` → `Run` → Gõ: `iisreset`
- Hoặc `iisreset /restart`

**Test sau khi Restart:**
1. Click site **"LogMonitoring"**
2. Bên phải, click **"Browse *:8103 (http)"**
3. Kiểm tra:
   - Dashboard load OK
   - Swagger UI: `http://localhost:8103/swagger`
   - API health: `http://localhost:8103/api`

**Cách 2: Sử dụng PowerShell**

```powershell
# Restart IIS (toàn bộ)
iisreset

# Hoặc restart chỉ Application Pool (khuyến nghị)
Restart-WebAppPool -Name "LogMonitoringPool"

# Hoặc Stop → Start để kiểm soát chính xác
Stop-WebAppPool -Name "LogMonitoringPool"
Start-Sleep -Seconds 2
Start-WebAppPool -Name "LogMonitoringPool"

# Mở browser test
Start-Process "http://localhost:8103"
Start-Process "http://localhost:8103/swagger"

# Verify Application Pool đang chạy
Get-WebAppPoolState -Name "LogMonitoringPool"
```

**Cách 3: Sử dụng Command Prompt**

```cmd
REM Restart IIS
iisreset /restart

REM Hoặc chỉ restart một App Pool (cần appcmd)
%windir%\system32\inetsrv\appcmd recycle apppool /apppool.name:"LogMonitoringPool"

REM Stop và Start riêng
%windir%\system32\inetsrv\appcmd stop apppool /apppool.name:"LogMonitoringPool"
%windir%\system32\inetsrv\appcmd start apppool /apppool.name:"LogMonitoringPool"
```

**Quick Test Checklist:**

✅ **Checklist sau khi Restart:**
- [ ] Application Pool **"LogMonitoringPool"** = Started
- [ ] Website **"LogMonitoring"** = Started
- [ ] Browse `http://localhost:8103` → Thấy dashboard
- [ ] Browse `http://localhost:8103/swagger` → Thấy API docs
- [ ] Test API: `http://localhost:8103/api` → Nhận JSON response
- [ ] Test stats: `http://localhost:8103/api/logs/stats` → Nhận stats
- [ ] Từ máy khác trong mạng: `http://<server-ip>:8103` → Kết nối OK
- [ ] Check logs: `C:\inetpub\LogMonitoring\Logs` → Không có errors

**Enable Auto-Start (Quan trọng cho Production):**

**Trong IIS Manager:**
1. Click **"Application Pools"** → **"LogMonitoringPool"**
2. Advanced Settings:
   - **Start Mode**: `AlwaysRunning`
   - **Preload Enabled**: `True` (cho website)
3. Click site **"LogMonitoring"**
4. Advanced Settings:
   - **Preload Enabled**: `True`

**Lợi ích:**
- Application khởi động cùng IIS/Windows
- Request đầu tiên không bị chậm (no cold start)
- Tự động restart nếu crash

---

## 6. Triển khai trên Linux

### 6.1. Cài đặt .NET Runtime

**Ubuntu/Debian:**
```bash
# Add Microsoft package repository
wget https://packages.microsoft.com/config/ubuntu/22.04/packages-microsoft-prod.deb -O packages-microsoft-prod.deb
sudo dpkg -i packages-microsoft-prod.deb
rm packages-microsoft-prod.deb

# Install .NET Runtime
sudo apt-get update
sudo apt-get install -y aspnetcore-runtime-8.0

# Verify
dotnet --list-runtimes
```

**CentOS/RHEL:**
```bash
# Add Microsoft repository
sudo rpm -Uvh https://packages.microsoft.com/config/centos/8/packages-microsoft-prod.rpm

# Install .NET Runtime
sudo dnf install aspnetcore-runtime-8.0

# Verify
dotnet --list-runtimes
```

### 6.2. Tạo User và Directory

```bash
# Tạo user để chạy application (không có shell login)
sudo useradd -r -s /bin/false logmonitor

# Tạo thư mục application
sudo mkdir -p /opt/logmonitoring
sudo mkdir -p /opt/logmonitoring/Logs
sudo mkdir -p /var/log/logmonitoring

# Chuyển quyền sở hữu
sudo chown -R logmonitor:logmonitor /opt/logmonitoring
sudo chown -R logmonitor:logmonitor /var/log/logmonitoring
```

### 6.3. Deploy Application

**Hệ thống đã có folder deploy backend sẵn, không cần build từ source code.**

**Cách 1: Copy từ Windows máy có source code**
```bash
# Trên máy Windows, zip folder publish
# Folder: LogMonitoringAPI\bin\Release\net8.0\publish

# Sau đó dùng SCP hoặc SFTP copy lên Linux server
# Từ Windows PowerShell hoặc Git Bash:
scp -r "I:\GitlabCloud\Log monitoring\Log\LogMonitoringAPI\bin\Release\net8.0\publish\*" user@linux-server:/tmp/logmonitoring/

# Trên Linux server
sudo mkdir -p /opt/logmonitoring/app
sudo mv /tmp/logmonitoring/* /opt/logmonitoring/app/
sudo chown -R logmonitor:logmonitor /opt/logmonitoring/app
sudo chmod +x /opt/logmonitoring/app/LogMonitoringAPI
```

**Cách 2: Dùng WinSCP hoặc FileZilla**
```bash
# 1. Trên Windows, mở WinSCP hoặc FileZilla
# 2. Connect đến Linux server
# 3. Upload folder: LogMonitoringAPI\bin\Release\net8.0\publish
# 4. Upload đến: /tmp/logmonitoring

# Trên Linux server, di chuyển files
sudo mkdir -p /opt/logmonitoring/app
sudo mv /tmp/logmonitoring/* /opt/logmonitoring/app/
sudo chown -R logmonitor:logmonitor /opt/logmonitoring/app
sudo chmod +x /opt/logmonitoring/app/LogMonitoringAPI
```

**Cách 3: Dùng zip archive**
```bash
# Trên Windows, tạo zip file từ folder publish
# Compress-Archive -Path "...\publish\*" -DestinationPath "LogMonitoring.zip"

# Copy file zip lên server
scp LogMonitoring.zip user@linux-server:/tmp/

# Trên Linux server, giải nén
sudo mkdir -p /opt/logmonitoring/app
cd /opt/logmonitoring/app
sudo unzip /tmp/LogMonitoring.zip
sudo chown -R logmonitor:logmonitor /opt/logmonitoring/app
sudo chmod +x /opt/logmonitoring/app/LogMonitoringAPI
```

### 6.4. Cấu hình Application

Tạo file `/opt/logmonitoring/app/appsettings.Production.json`:

```bash
sudo tee /opt/logmonitoring/app/appsettings.Production.json > /dev/null <<EOF
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning"
    }
  },
  "AllowedHosts": "*",
  "MongoDbSettings": {
    "ConnectionString": "mongodb://logmonitor:LogMonitorPassword456!@localhost:27017",
    "DatabaseName": "LogMonitoring",
    "LogCollectionName": "Logs",
    "ApplicationCollectionName": "Applications"
  },
  "LogRetentionSettings": {
    "Enabled": true,
    "RetentionDays": 30,
    "CleanupIntervalMinutes": 1440,
    "BatchSize": 1000,
    "CleanupHour": 2
  }
}
EOF

sudo chown logmonitor:logmonitor /opt/logmonitoring/app/appsettings.Production.json
```

### 6.5. Tạo Systemd Service

Tạo file `/etc/systemd/system/logmonitoring.service`:

```bash
sudo tee /etc/systemd/system/logmonitoring.service > /dev/null <<EOF
[Unit]
Description=Log Monitoring API Service
After=network.target mongod.service
Wants=mongod.service

[Service]
Type=notify
User=logmonitor
Group=logmonitor
WorkingDirectory=/opt/logmonitoring/app
ExecStart=/usr/bin/dotnet /opt/logmonitoring/app/LogMonitoringAPI.dll
Restart=always
RestartSec=10
KillSignal=SIGINT
SyslogIdentifier=logmonitoring
Environment=ASPNETCORE_ENVIRONMENT=Production
Environment=DOTNET_PRINT_TELEMETRY_MESSAGE=false
Environment=ASPNETCORE_URLS=http://0.0.0.0:8103

# Hardening
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/opt/logmonitoring/app/Logs /var/log/logmonitoring

# Logging
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF
```

### 6.6. Khởi động Service

```bash
# Reload systemd
sudo systemctl daemon-reload

# Enable auto-start on boot
sudo systemctl enable logmonitoring

# Start service
sudo systemctl start logmonitoring

# Check status
sudo systemctl status logmonitoring

# View logs
sudo journalctl -u logmonitoring -f
```

### 6.7. Cấu hình Firewall

**UFW (Ubuntu/Debian):**
```bash
# Allow HTTP
sudo ufw allow 8103/tcp comment 'Log Monitoring API HTTP'

# Allow HTTPS (nếu có)
sudo ufw allow 8104/tcp comment 'Log Monitoring API HTTPS'

# Enable firewall
sudo ufw enable

# Check status
sudo ufw status
```

**firewalld (CentOS/RHEL):**
```bash
# Allow HTTP
sudo firewall-cmd --permanent --add-port=8103/tcp
sudo firewall-cmd --permanent --add-port=8104/tcp

# Reload firewall
sudo firewall-cmd --reload

# Check
sudo firewall-cmd --list-ports
```

### 6.8. Cấu hình Nginx Reverse Proxy (Optional)

Nếu muốn dùng domain name và HTTPS với Let's Encrypt:

**Cài đặt Nginx:**
```bash
sudo apt-get install -y nginx
```

**Tạo Nginx config** `/etc/nginx/sites-available/logmonitoring`:

```nginx
upstream logmonitoring_backend {
    server 127.0.0.1:8103;
    keepalive 32;
}

server {
    listen 80;
    server_name logs.yourdomain.com;

    # Redirect HTTP to HTTPS
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl http2;
    server_name logs.yourdomain.com;

    # SSL certificate (sẽ cấu hình sau với certbot)
    ssl_certificate /etc/letsencrypt/live/logs.yourdomain.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/logs.yourdomain.com/privkey.pem;

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;

    # Security headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;

    # Client body size (cho log upload lớn)
    client_max_body_size 10M;

    location / {
        proxy_pass http://logmonitoring_backend;
        proxy_http_version 1.1;

        # Headers
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Connection keep-alive;

        # Timeouts
        proxy_connect_timeout 60s;
        proxy_send_timeout 60s;
        proxy_read_timeout 60s;

        # Buffering
        proxy_buffering off;
        proxy_request_buffering off;
    }

    # Health check endpoint
    location /api {
        proxy_pass http://logmonitoring_backend;
        access_log off;
    }
}
```

**Enable site và test:**
```bash
# Symlink
sudo ln -s /etc/nginx/sites-available/logmonitoring /etc/nginx/sites-enabled/

# Test config
sudo nginx -t

# Restart nginx
sudo systemctl restart nginx
```

**Cài đặt Let's Encrypt SSL (Free HTTPS):**
```bash
# Install certbot
sudo apt-get install -y certbot python3-certbot-nginx

# Get certificate
sudo certbot --nginx -d logs.yourdomain.com

# Auto-renewal (certbot tự động tạo cron job)
sudo certbot renew --dry-run
```

### 6.9. Kiểm tra Deployment

```bash
# Check service status
sudo systemctl status logmonitoring

# Test API endpoint
curl http://localhost:8103/api

# Test stats endpoint
curl http://localhost:8103/api/logs/stats

# View application logs
sudo journalctl -u logmonitoring -n 100 --no-pager

# View application file logs
sudo tail -f /opt/logmonitoring/app/Logs/log-*.txt

# Test log ingestion
curl -X POST http://localhost:8103/api/events/raw \
  -H "Content-Type: application/vnd.serilog.clef" \
  -d '{"@t":"2025-11-04T10:00:00.000Z","@l":"Information","@m":"Test log from curl"}'
```

---

## 7. Triển khai trên macOS

Tương tự Linux nhưng có một số điểm khác biệt:

### 7.1. Cài đặt .NET Runtime

```bash
# Cài đặt Homebrew (nếu chưa có)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Cài .NET Runtime
brew install --cask dotnet-sdk

# Verify
dotnet --list-runtimes
```

### 7.2. Deploy Application

**Hệ thống đã có folder deploy backend sẵn.**

```bash
# Tạo thư mục
sudo mkdir -p /usr/local/logmonitoring
sudo mkdir -p /usr/local/logmonitoring/Logs

# Copy application từ folder publish
# Nếu đang ở máy Windows, cần transfer files qua (dùng SCP, AirDrop, USB, etc.)
# Giả sử đã copy vào /tmp/logmonitoring

sudo cp -r /tmp/logmonitoring/* /usr/local/logmonitoring/

# Set permissions
sudo chown -R $(whoami):staff /usr/local/logmonitoring
sudo chmod +x /usr/local/logmonitoring/LogMonitoringAPI
```

**Transfer từ Windows sang macOS:**
```bash
# Cách 1: Dùng SCP từ macOS terminal
scp -r user@windows-pc:"I:/GitlabCloud/Log monitoring/Log/LogMonitoringAPI/bin/Release/net8.0/publish/*" /tmp/logmonitoring/

# Cách 2: Dùng AirDrop
# - Trên Windows, zip folder publish
# - Transfer qua AirDrop (nếu Mac gần)
# - Giải nén vào /tmp/logmonitoring

# Cách 3: Dùng USB drive
# - Copy folder publish vào USB trên Windows
# - Cắm USB vào Mac
# - Copy từ USB vào /tmp/logmonitoring
```

### 7.3. Tạo LaunchDaemon (tương đương systemd)

Tạo file `/Library/LaunchDaemons/com.logmonitoring.api.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.logmonitoring.api</string>

    <key>ProgramArguments</key>
    <array>
        <string>/usr/local/share/dotnet/dotnet</string>
        <string>/usr/local/logmonitoring/LogMonitoringAPI.dll</string>
    </array>

    <key>WorkingDirectory</key>
    <string>/usr/local/logmonitoring</string>

    <key>RunAtLoad</key>
    <true/>

    <key>KeepAlive</key>
    <true/>

    <key>StandardOutPath</key>
    <string>/usr/local/logmonitoring/Logs/stdout.log</string>

    <key>StandardErrorPath</key>
    <string>/usr/local/logmonitoring/Logs/stderr.log</string>

    <key>EnvironmentVariables</key>
    <dict>
        <key>ASPNETCORE_ENVIRONMENT</key>
        <string>Production</string>
        <key>ASPNETCORE_URLS</key>
        <string>http://0.0.0.0:8103</string>
    </dict>
</dict>
</plist>
```

### 7.4. Load và Start Service

```bash
# Load service
sudo launchctl load /Library/LaunchDaemons/com.logmonitoring.api.plist

# Start service
sudo launchctl start com.logmonitoring.api

# Check status
sudo launchctl list | grep logmonitoring

# View logs
tail -f /usr/local/logmonitoring/Logs/stdout.log
tail -f /usr/local/logmonitoring/Logs/stderr.log
```

### 7.5. Cấu hình macOS Firewall

```bash
# Kiểm tra firewall status
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate

# Allow incoming connections
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --add /usr/local/share/dotnet/dotnet
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp /usr/local/share/dotnet/dotnet
```

### 7.6. Test Deployment

```bash
# Test API
curl http://localhost:8103/api

# Open browser
open http://localhost:8103
```

---

## 8. Cấu hình Client gửi Log

Sau khi Log Monitoring API server đã chạy, cần cấu hình các ứng dụng client để gửi log.

### 8.1. Yêu cầu cho Client Application

**Packages cần thiết:**
- `log4net` (version 2.0.17+)
- `Seq.Client.Log4Net`

**Cài đặt:** Sử dụng NuGet Package Manager hoặc Package Manager Console trong Visual Studio.

### 8.2. Cấu hình log4net.config với API Key

Tạo file `log4net.config` trong thư mục root của ứng dụng client.

**Ví dụ 1: Cấu hình Development (Test local)**

```xml
<?xml version="1.0" encoding="utf-8" ?>
<log4net>
  <appender name="SeqAppender" type="Seq.Client.Log4Net.SeqAppender, Seq.Client.Log4Net">
    <serverUrl value="http://localhost:5000" />
    <bufferSize value="100" />
  </appender>

  <root>
    <level value="ALL" />
    <appender-ref ref="SeqAppender" />
  </root>
</log4net>
```

**Ví dụ 2: Cấu hình Production với API Key (Khuyến nghị)**

```xml
<?xml version="1.0" encoding="utf-8" ?>
<log4net>
  <appender name="SeqAppender" type="Seq.Client.Log4Net.SeqAppender, Seq.Client.Log4Net">
    <serverUrl value="http://192.168.1.201:8103" />
    <apiKey value="EMR" />
    <bufferSize value="1000" />
  </appender>

  <!-- Backup: ghi log ra file local nếu server không kết nối được -->
  <appender name="RollingFileAppender" type="log4net.Appender.RollingFileAppender">
    <file value="logs/app-" />
    <appendToFile value="true" />
    <rollingStyle value="Date" />
    <datePattern value="yyyy-MM-dd'.log'" />
    <staticLogFileName value="false" />
    <maxSizeRollBackups value="10" />
    <layout type="log4net.Layout.PatternLayout">
      <conversionPattern value="%date [%thread] %-5level %logger - %message%newline%exception" />
    </layout>
  </appender>

  <root>
    <level value="INFO" />
    <appender-ref ref="SeqAppender" />
    <appender-ref ref="RollingFileAppender" />
  </root>
</log4net>
```

**Ví dụ 3: Các ứng dụng khác nhau**

```xml
<!-- HIS Application -->
<appender name="SeqAppender" type="Seq.Client.Log4Net.SeqAppender, Seq.Client.Log4Net">
  <serverUrl value="http://192.168.1.201:8103" />
  <apiKey value="HIS" />
</appender>

<!-- MOS Application -->
<appender name="SeqAppender" type="Seq.Client.Log4Net.SeqAppender, Seq.Client.Log4Net">
  <serverUrl value="http://192.168.1.201:8103" />
  <apiKey value="MOS" />
</appender>

<!-- EMR Application -->
<appender name="SeqAppender" type="Seq.Client.Log4Net.SeqAppender, Seq.Client.Log4Net">
  <serverUrl value="http://192.168.1.201:8103" />
  <apiKey value="EMR" />
</appender>

<!-- SAR Application -->
<appender name="SeqAppender" type="Seq.Client.Log4Net.SeqAppender, Seq.Client.Log4Net">
  <serverUrl value="http://192.168.1.201:8103" />
  <apiKey value="SAR" />
</appender>
```

### 8.3. API Key - Mã ứng dụng

**API Key chính là Application Code, giá trị chỉ cần trùng với mã ứng dụng:**

```xml
<apiKey value="EMR" />   <!-- Electronic Medical Record -->
<apiKey value="HIS" />   <!-- Hospital Information System -->
<apiKey value="MOS" />   <!-- Medical Operations System -->
<apiKey value="SAR" />   <!-- System Application Records -->
```

**Lưu ý:**
- **API Key = Application Code** (không cần thêm suffix)
- Giá trị chỉ cần là mã ứng dụng đơn giản: `EMR`, `HIS`, `MOS`, `SAR`, etc.
- Hệ thống sẽ sử dụng giá trị này để phân loại logs theo ứng dụng
- Nếu không có API Key, hệ thống sẽ tự động tạo với code "Unknown"

### 8.4. Application Codes (Mã ứng dụng)

Danh sách các Application Code chuẩn:

| Application Code | Tên đầy đủ | Mô tả |
|------------------|------------|-------|
| **EMR** | Electronic Medical Record | Hồ sơ bệnh án điện tử |
| **HIS** | Hospital Information System | Hệ thống thông tin bệnh viện |
| **MOS** | Medical Operations System | Hệ thống vận hành y tế |
| **SAR** | System Application Records | Hệ thống lưu trữ hồ sơ |
| **ACS** | Access Control System | Hệ thống kiểm soát truy cập |
| **SDA** | System Data Application | Ứng dụng dữ liệu hệ thống |
| **MRS** | Medical Records System | Hệ thống hồ sơ y tế |

**Custom Application Codes:**
- Bạn có thể sử dụng bất kỳ mã nào, hệ thống sẽ tự động đăng ký
- Khuyến nghị: Dùng 2-4 ký tự viết hoa
- Ví dụ: `PACS`, `LIS`, `RIS`, `DICOM`, etc.

### 8.5. Copy file log4net.config vào Project

**Trong Visual Studio:**
1. Tạo file `log4net.config` trong project
2. Right-click vào file → **Properties**
3. Set **"Copy to Output Directory"** = **"Copy if newer"** hoặc **"Copy always"**

**Hoặc chỉnh sửa `.csproj`:**
```xml
<ItemGroup>
  <None Update="log4net.config">
    <CopyToOutputDirectory>PreserveNewest</CopyToOutputDirectory>
  </None>
</ItemGroup>
```

### 8.6. Test Client Configuration

Sau khi cấu hình xong, kiểm tra:

1. **Chạy ứng dụng client** (có log4net đã cấu hình)
2. **Mở Web Dashboard**: `http://192.168.1.201:8103`
3. **Kiểm tra logs**:
   - Filter by Application để xem logs của ứng dụng
   - Verify Application Code hiển thị đúng
   - Check timestamps và log levels

**Test nhanh bằng curl:**
```bash
# Test gửi log thủ công với apiKey
curl -X POST http://192.168.1.201:8103/api/events/raw?apiKey=TEST \
  -H "Content-Type: application/vnd.serilog.clef" \
  -d '{"@t":"2025-11-04T10:00:00Z","@l":"Information","@m":"Test log from curl"}'
```

**Verify trên Dashboard:**
- Application: `TEST`
- Message: "Test log from curl"
- Timestamp: 2025-11-04 10:00:00

---

## 9. Cấu hình Firewall và Bảo mật

### 9.1. Firewall Rules Summary

| Nguồn | Đích | Port | Protocol | Mục đích |
|-------|------|------|----------|----------|
| Client Apps | Log API Server | 8103 | TCP/HTTP | Gửi log |
| Client Apps | Log API Server | 8104 | TCP/HTTPS | Gửi log (secure) |
| Log API Server | MongoDB | 27017 | TCP | Database connection |
| Users | Log API Server | 8103, 8104 | TCP/HTTP(S) | Web dashboard |

### 9.2. Bảo mật MongoDB

**Chỉ bind localhost (nếu MongoDB và API cùng server):**

File `/etc/mongod.conf`:
```yaml
net:
  port: 27017
  bindIp: 127.0.0.1  # Chỉ accept local connections
```

**Nếu MongoDB ở server riêng, bind specific IP:**
```yaml
net:
  port: 27017
  bindIp: 127.0.0.1,192.168.1.201  # Accept từ localhost và API server
```

**Enable authentication (Khuyến nghị):**
```yaml
security:
  authorization: enabled
```

Restart MongoDB sau khi thay đổi:
```bash
sudo systemctl restart mongod
```

### 9.3. Bảo mật API Server

**HTTPS Only (Production):**

Chỉnh sửa `appsettings.Production.json`:
```json
{
  "Kestrel": {
    "Endpoints": {
      "Https": {
        "Url": "https://0.0.0.0:8104",
        "Certificate": {
          "Path": "/path/to/certificate.pfx",
          "Password": "CertificatePassword"
        }
      }
    }
  }
}
```

**Hoặc dùng nginx/IIS làm TLS termination**

**Enable CORS với whitelist:**

Chỉnh sửa `Program.cs`:
```csharp
builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowSpecificOrigins", policy =>
    {
        policy.WithOrigins(
                "http://192.168.1.100",
                "http://192.168.1.101",
                "https://dashboard.yourdomain.com"
            )
            .AllowAnyMethod()
            .AllowAnyHeader();
    });
});

// Trong app configuration
app.UseCors("AllowSpecificOrigins");
```

**API Key Authentication (TODO - sẽ implement sau):**

Hiện tại system hỗ trợ application code nhưng chưa có authentication thật sự.
Các bước để thêm authentication:

1. Tạo API keys trong database
2. Validate API key trong middleware
3. Restrict các endpoint query theo quyền

### 9.4. Rate Limiting (Chống DDoS/Spam)

Thêm vào `Program.cs`:

```csharp
using System.Threading.RateLimiting;

builder.Services.AddRateLimiter(options =>
{
    options.AddFixedWindowLimiter("api", options =>
    {
        options.PermitLimit = 1000;  // 1000 requests
        options.Window = TimeSpan.FromMinutes(1);  // per minute
        options.QueueProcessingOrder = QueueProcessingOrder.OldestFirst;
        options.QueueLimit = 100;
    });
});

// Trong app configuration
app.UseRateLimiter();
```

Áp dụng lên endpoints:
```csharp
[EnableRateLimiting("api")]
[HttpPost("events/raw")]
public async Task<IActionResult> IngestLog() { ... }
```

### 9.5. Security Checklist

**Production Deployment Checklist:**

- [ ] HTTPS được enable với valid certificate
- [ ] MongoDB authentication được bật
- [ ] MongoDB chỉ accept connections từ trusted IPs
- [ ] Firewall rules được cấu hình đúng
- [ ] CORS được configure với whitelist (không dùng AllowAll)
- [ ] Rate limiting được enable
- [ ] Application codes được manage và track
- [ ] Logs của API server được monitor
- [ ] Backup MongoDB định kỳ
- [ ] Update .NET runtime và MongoDB định kỳ
- [ ] Monitoring và alerting được setup
- [ ] User access control (nếu có web dashboard login)

---

## 10. Kiểm tra và Vận hành

### 10.1. Health Check Commands

**API Server Health:**
```bash
# Basic health check
curl http://localhost:8103/api

# Expected response:
# {
#   "service": "Log Monitoring API",
#   "version": "1.0.0",
#   "status": "Healthy",
#   "timestamp": "2025-11-04T10:30:00Z"
# }

# Statistics check
curl http://localhost:8103/api/logs/stats

# Expected response:
# {
#   "total": 12345,
#   "information": 10000,
#   "warning": 1500,
#   "error": 800,
#   "debug": 45
# }

# Applications check
curl http://localhost:8103/api/logs/applications

# Expected response:
# [
#   { "code": "EMR", "name": "Electronic Medical Record", "count": 5000 },
#   { "code": "HIS", "name": "Hospital Information System", "count": 4000 }
# ]
```

**MongoDB Health:**
```bash
# Connect to MongoDB
mongosh mongodb://localhost:27017/LogMonitoring

# Check collections
> show collections
Applications
Logs

# Count logs
> db.Logs.countDocuments()
12345

# Count by level
> db.Logs.aggregate([
  { $group: { _id: "$@l", count: { $sum: 1 } } }
])

# Recent logs
> db.Logs.find().sort({ "@t": -1 }).limit(5).pretty()

# Check indexes
> db.Logs.getIndexes()
```

**Service Status:**

Windows:
```powershell
# IIS Application Pool
Get-WebAppPoolState -Name "LogMonitoringPool"

# Windows Service (nếu dùng)
Get-Service -Name "LogMonitoring"
```

Linux:
```bash
# Systemd service
sudo systemctl status logmonitoring

# Process
ps aux | grep LogMonitoringAPI

# Ports
sudo netstat -tlnp | grep 8103
```

### 10.2. Log Ingestion Test

**Test với curl:**
```bash
# Test CLEF format
curl -X POST http://localhost:8103/api/events/raw \
  -H "Content-Type: application/vnd.serilog.clef" \
  -H "X-Application-Code: TEST" \
  -d '{"@t":"2025-11-04T10:30:00.000Z","@l":"Information","@m":"Test log from curl","MachineName":"TestServer"}'

# Expected response: 201 Created

# Test JSON array format
curl -X POST http://localhost:8103/api/events \
  -H "Content-Type: application/json" \
  -d '[
    {"@t":"2025-11-04T10:30:00.000Z","@l":"Information","@m":"Test 1"},
    {"@t":"2025-11-04T10:31:00.000Z","@l":"Warning","@m":"Test 2"}
  ]'

# Expected response: 201 Created with count
```

**Test với PowerShell:**
```powershell
# Test CLEF
$body = @'
{"@t":"2025-11-04T10:30:00.000Z","@l":"Error","@m":"Test error from PowerShell","Exception":"Test exception stack trace"}
'@

Invoke-RestMethod -Uri "http://localhost:8103/api/events/raw" `
  -Method Post `
  -ContentType "application/vnd.serilog.clef" `
  -Headers @{"X-Application-Code"="PWSH-TEST"} `
  -Body $body
```

**Verify logs trong database:**
```bash
mongosh mongodb://localhost:27017/LogMonitoring

> db.Logs.find({ "@m": /Test/ }).sort({ "@t": -1 }).limit(10).pretty()
```

**Verify logs trên dashboard:**
Mở browser: `http://localhost:8103`
- Filter by Application: TEST, PWSH-TEST
- Filter by Level: Information, Warning, Error
- Search text: "Test"

### 10.3. Performance Monitoring

**MongoDB Performance:**
```javascript
// Slow query profiling
mongosh
> use LogMonitoring
> db.setProfilingLevel(1, { slowms: 100 })  // Log queries > 100ms
> db.system.profile.find().sort({ ts: -1 }).limit(10).pretty()

// Index usage stats
> db.Logs.aggregate([
  { $indexStats: {} }
])

// Collection stats
> db.Logs.stats()
```

**API Server Performance:**
```bash
# Monitor with systemd (Linux)
sudo journalctl -u logmonitoring -f | grep -E "(Performance|Slow|Error)"

# Monitor logs (Windows)
Get-Content "C:\inetpub\LogMonitoring\Logs\log-$(Get-Date -Format 'yyyyMMdd').txt" -Tail 50 -Wait
```

**Network Performance:**
```bash
# Check connections
netstat -an | grep 8103

# Monitor bandwidth (Linux)
sudo iftop -i eth0 -f "port 8103"

# Monitor requests rate
watch -n 1 'curl -s http://localhost:8103/api/logs/stats'
```

### 10.4. Backup và Restore

**MongoDB Backup:**
```bash
# Full backup
mongodump --uri="mongodb://logmonitor:password@localhost:27017/LogMonitoring" \
  --out="/backup/logmonitoring/$(date +%Y%m%d)"

# Backup specific collection
mongodump --uri="mongodb://localhost:27017/LogMonitoring" \
  --collection=Logs \
  --out="/backup/logs/$(date +%Y%m%d)"

# Compressed backup
mongodump --uri="mongodb://localhost:27017/LogMonitoring" \
  --gzip \
  --archive="/backup/logmonitoring-$(date +%Y%m%d).gz"
```

**MongoDB Restore:**
```bash
# Full restore
mongorestore --uri="mongodb://localhost:27017" \
  /backup/logmonitoring/20251104/

# Restore specific collection
mongorestore --uri="mongodb://localhost:27017/LogMonitoring" \
  --collection=Logs \
  /backup/logs/20251104/LogMonitoring/Logs.bson

# Restore from compressed archive
mongorestore --uri="mongodb://localhost:27017" \
  --gzip \
  --archive="/backup/logmonitoring-20251104.gz"
```

**Automated Backup Script (Linux):**
```bash
#!/bin/bash
# /opt/scripts/backup-logmonitoring.sh

BACKUP_DIR="/backup/logmonitoring"
RETENTION_DAYS=7
DATE=$(date +%Y%m%d-%H%M%S)

# Create backup
mongodump --uri="mongodb://logmonitor:password@localhost:27017/LogMonitoring" \
  --gzip \
  --archive="${BACKUP_DIR}/logmonitoring-${DATE}.gz"

# Delete old backups
find ${BACKUP_DIR} -name "logmonitoring-*.gz" -mtime +${RETENTION_DAYS} -delete

echo "Backup completed: logmonitoring-${DATE}.gz"
```

**Cron job cho backup tự động:**
```bash
# Edit crontab
crontab -e

# Backup daily at 2 AM
0 2 * * * /opt/scripts/backup-logmonitoring.sh >> /var/log/backup-logmonitoring.log 2>&1
```

### 10.5. Maintenance Tasks

**Log Retention (Tự động):**

System đã có tích hợp Log Retention service:
- Retention days: 30 (configurable trong appsettings.json)
- Cleanup time: 2:00 AM UTC
- Batch size: 1000 logs per batch

Check retention settings:
```json
{
  "LogRetentionSettings": {
    "Enabled": true,
    "RetentionDays": 30,
    "CleanupIntervalMinutes": 1440,
    "BatchSize": 1000,
    "CleanupHour": 2
  }
}
```

**Manual cleanup (nếu cần):**
```javascript
mongosh mongodb://localhost:27017/LogMonitoring

// Xóa logs cũ hơn 30 ngày
> var cutoffDate = new Date();
> cutoffDate.setDate(cutoffDate.getDate() - 30);
> db.Logs.deleteMany({ "@t": { $lt: cutoffDate } })

// Xóa logs theo application
> db.Logs.deleteMany({ "Application": "TEST" })

// Xóa logs theo level
> db.Logs.deleteMany({ "@l": "Debug" })
```

**Database Optimization:**
```javascript
// Compact collection
> db.Logs.compact()

// Rebuild indexes
> db.Logs.reIndex()

// Analyze query performance
> db.Logs.explain().find({ "@l": "Error" }).sort({ "@t": -1 })
```

**Disk Space Monitoring:**
```bash
# Linux
df -h /var/lib/mongodb
du -sh /var/lib/mongodb/LogMonitoring

# Windows
Get-PSDrive C | Select-Object Used,Free
```

### 10.6. Monitoring & Alerting Setup

**Prometheus + Grafana (Advanced):**

Thêm metrics endpoint trong API:
```csharp
// Install: dotnet add package prometheus-net.AspNetCore
using Prometheus;

var app = builder.Build();

// Add metrics endpoint
app.UseMetricServer();  // /metrics
app.UseHttpMetrics();
```

**Simple monitoring script (Linux):**
```bash
#!/bin/bash
# /opt/scripts/monitor-logmonitoring.sh

API_URL="http://localhost:8103/api"
EMAIL="admin@example.com"

# Check API health
if ! curl -sf $API_URL > /dev/null; then
    echo "Log Monitoring API is DOWN!" | mail -s "ALERT: Log Monitoring API Down" $EMAIL
    systemctl restart logmonitoring
fi

# Check MongoDB
if ! mongosh --quiet --eval "db.adminCommand('ping')" > /dev/null 2>&1; then
    echo "MongoDB is DOWN!" | mail -s "ALERT: MongoDB Down" $EMAIL
    systemctl restart mongod
fi

# Check disk space
DISK_USAGE=$(df -h /var/lib/mongodb | awk 'NR==2 {print $5}' | sed 's/%//')
if [ $DISK_USAGE -gt 80 ]; then
    echo "Disk usage is at ${DISK_USAGE}%!" | mail -s "WARNING: High Disk Usage" $EMAIL
fi
```

**Cron job cho monitoring:**
```bash
# Check every 5 minutes
*/5 * * * * /opt/scripts/monitor-logmonitoring.sh
```

---

## 11. Xử lý Sự cố

### 11.1. API Server không khởi động

**Triệu chứng:**
- Service không start được
- Port 8103 không listen

**Kiểm tra:**
```bash
# Linux
sudo journalctl -u logmonitoring -n 100 --no-pager

# Windows
Get-Content "C:\inetpub\LogMonitoring\Logs\log-*.txt" -Tail 100
```

**Nguyên nhân thường gặp:**

1. **Port đã được sử dụng:**
   ```bash
   # Linux
   sudo netstat -tlnp | grep 8103
   sudo lsof -i :8103

   # Windows
   netstat -ano | findstr :8103
   ```

   **Giải pháp:** Đổi port trong appsettings.json hoặc kill process đang dùng port

2. **MongoDB không kết nối được:**
   ```bash
   # Test MongoDB connection
   mongosh mongodb://localhost:27017/LogMonitoring
   ```

   **Giải pháp:**
   - Start MongoDB service
   - Check connection string trong appsettings.json
   - Check MongoDB credentials

3. **Missing dependencies:**
   ```bash
   # Check .NET runtime
   dotnet --list-runtimes
   ```

   **Giải pháp:** Cài đặt ASP.NET Core Runtime 8.0

4. **Permission issues (Linux):**
   ```bash
   # Check file ownership
   ls -la /opt/logmonitoring/app

   # Fix permissions
   sudo chown -R logmonitor:logmonitor /opt/logmonitoring/app
   sudo chmod +x /opt/logmonitoring/app/LogMonitoringAPI
   ```

### 11.2. Client không gửi được log

**Triệu chứng:**
- Application chạy nhưng không thấy log trên dashboard
- Timeout khi gửi log

**Kiểm tra:**

1. **Test API endpoint từ client:**
   ```bash
   # Từ máy client
   curl http://192.168.1.201:8103/api
   ```

   Nếu không connect được → vấn đề network/firewall

2. **Check firewall:**
   ```bash
   # Linux server
   sudo ufw status
   sudo iptables -L -n

   # Windows server
   Get-NetFirewallRule | Where-Object {$_.LocalPort -eq 8103}
   ```

3. **Check client log4net config:**
   - Kiểm tra `serverUrl` đúng chưa
   - Kiểm tra `bufferSize` (nếu quá lớn, log sẽ không gửi ngay)
   - Thử giảm `bufferSize` xuống 1 để test

4. **Enable debug trên client:**
   ```xml
   <!-- Thêm vào log4net.config -->
   <log4net debug="true">
     ...
   </log4net>
   ```

   Debug output sẽ ra console/debug window

5. **Test với curl:**
   ```bash
   curl -X POST http://192.168.1.201:8103/api/events/raw \
     -H "Content-Type: application/vnd.serilog.clef" \
     -d '{"@t":"2025-11-04T10:00:00.000Z","@l":"Information","@m":"Test"}'
   ```

### 11.3. Dashboard không hiển thị log

**Triệu chứng:**
- Dashboard load được nhưng không có log
- Statistics = 0

**Kiểm tra:**

1. **API có data không:**
   ```bash
   curl http://localhost:8103/api/logs/stats
   curl http://localhost:8103/api/logs/recent?count=10
   ```

2. **MongoDB có data không:**
   ```javascript
   mongosh mongodb://localhost:27017/LogMonitoring
   > db.Logs.countDocuments()
   > db.Logs.findOne()
   ```

3. **Browser console errors:**
   - Mở F12 Developer Tools
   - Check tab Console cho JavaScript errors
   - Check tab Network cho failed API calls

4. **CORS issues:**
   Nếu thấy lỗi CORS trong browser console:
   ```
   Access to fetch at 'http://...' from origin 'http://...' has been blocked by CORS policy
   ```

   **Giải pháp:** Check CORS config trong Program.cs

5. **Filter quá strict:**
   - Reset filter về default
   - Check time range (mặc định là last 24 hours)
   - Check level filter (có bao gồm level của logs không)

### 11.4. Performance vấn đề

**Triệu chứng:**
- Dashboard load chậm
- API response chậm
- High CPU/Memory usage

**Kiểm tra:**

1. **MongoDB indexes:**
   ```javascript
   mongosh
   > use LogMonitoring
   > db.Logs.getIndexes()
   ```

   **Phải có các indexes:**
   - `{ "@t": -1 }` - Timestamp descending
   - `{ "@l": 1 }` - Level
   - `{ "Application": 1 }` - Application
   - Text index cho search

   **Tạo indexes nếu thiếu:**
   ```javascript
   > db.Logs.createIndex({ "@t": -1 })
   > db.Logs.createIndex({ "@l": 1 })
   > db.Logs.createIndex({ "Application": 1 })
   > db.Logs.createIndex({
       "@m": "text",
       "@mt": "text",
       "@x": "text"
     }, {
       name: "text_search_index"
     })
   ```

2. **Too much data:**
   ```javascript
   > db.Logs.countDocuments()
   ```

   Nếu > 10 triệu documents → cần cleanup hoặc archiving

3. **MongoDB performance:**
   ```javascript
   > db.serverStatus()
   > db.currentOp()
   ```

4. **API Server resources:**
   ```bash
   # Linux
   top
   htop
   sudo systemctl status logmonitoring

   # Windows
   Get-Process | Where-Object {$_.Name -like "*LogMonitoring*"}
   ```

**Giải pháp:**
- Tăng `pageSize` trong search (giảm số requests)
- Enable retention policy để xóa log cũ
- Scale MongoDB (replica set, sharding)
- Optimize queries

### 11.5. MongoDB issues

**Triệu chứng:**
- Connection timeout
- Slow queries
- Disk full

**Kiểm tra:**

1. **MongoDB running:**
   ```bash
   # Linux
   sudo systemctl status mongod

   # Windows
   net start MongoDB
   ```

2. **Connection test:**
   ```bash
   mongosh mongodb://localhost:27017
   ```

3. **Disk space:**
   ```bash
   df -h /var/lib/mongodb
   ```

4. **MongoDB logs:**
   ```bash
   # Linux
   sudo tail -f /var/log/mongodb/mongod.log

   # Windows
   Get-Content "C:\Program Files\MongoDB\Server\7.0\log\mongod.log" -Tail 50
   ```

**Giải pháp:**

1. **Disk full:**
   - Delete old logs: `db.Logs.deleteMany({ "@t": { $lt: cutoffDate } })`
   - Compact database: `db.Logs.compact()`
   - Move to larger disk

2. **High memory usage:**
   - Limit WiredTiger cache:
     ```yaml
     # mongod.conf
     storage:
       wiredTiger:
         engineConfig:
           cacheSizeGB: 2
     ```

3. **Connection pool exhausted:**
   - Increase connection pool size trong appsettings.json:
     ```json
     {
       "MongoDbSettings": {
         "ConnectionString": "mongodb://localhost:27017/?maxPoolSize=200"
       }
     }
     ```

### 11.6. Common Error Messages

**Error:** `MongoConnectionException: A timeout occurred after 30000ms`

**Nguyên nhân:** MongoDB không chạy hoặc không accessible

**Giải pháp:**
```bash
# Start MongoDB
sudo systemctl start mongod  # Linux
net start MongoDB  # Windows

# Check connection string
# Verify IP/port đúng chưa
```

---

**Error:** `System.IO.IOException: Failed to bind to address http://0.0.0.0:8103`

**Nguyên nhân:** Port đã được sử dụng

**Giải pháp:**
```bash
# Find process using port
sudo lsof -i :8103  # Linux
netstat -ano | findstr :8103  # Windows

# Kill process or change port in appsettings.json
```

---

**Error:** `401 Unauthorized` khi gửi log

**Nguyên nhân:** API key/authentication issues

**Giải pháp:**
- Hiện tại system chưa yêu cầu authentication
- Check có middleware nào block request không
- Verify CORS settings

---

**Error:** `CORS policy has blocked the request`

**Nguyên nhân:** Cross-origin request bị block

**Giải pháp:**
```csharp
// Program.cs
builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowAll", policy =>
    {
        policy.AllowAnyOrigin()
              .AllowAnyMethod()
              .AllowAnyHeader();
    });
});

app.UseCors("AllowAll");
```

---

**Error:** `Seq.Client.Log4Net.dll not found`

**Nguyên nhân:** Missing DLL trong client application

**Giải pháp:**
```bash
# Reinstall package
dotnet add package Seq.Client.Log4Net --force

# Restore
dotnet restore
```

---

### 11.7. Emergency Recovery

**Nếu hệ thống hoàn toàn down:**

1. **Stop tất cả services:**
   ```bash
   # Linux
   sudo systemctl stop logmonitoring
   sudo systemctl stop mongod

   # Windows
   iisreset /stop
   net stop MongoDB
   ```

2. **Backup current state:**
   ```bash
   mongodump --uri="mongodb://localhost:27017/LogMonitoring" \
     --out="/backup/emergency-$(date +%Y%m%d-%H%M%S)"
   ```

3. **Check logs:**
   - MongoDB logs
   - API server logs
   - System logs

4. **Verify configurations:**
   - appsettings.json
   - mongod.conf
   - Firewall rules

5. **Restart từng service từng bước:**
   ```bash
   # Start MongoDB first
   sudo systemctl start mongod
   mongosh  # Verify connection

   # Then start API
   sudo systemctl start logmonitoring
   curl http://localhost:8103/api  # Verify API
   ```

6. **Test với simple log:**
   ```bash
   curl -X POST http://localhost:8103/api/events/raw \
     -H "Content-Type: application/vnd.serilog.clef" \
     -d '{"@t":"2025-11-04T10:00:00.000Z","@l":"Information","@m":"Test after recovery"}'
   ```

---

## Kết luận

Tài liệu này cung cấp hướng dẫn chi tiết triển khai hệ thống Log Monitoring trên:
- **Windows Server với IIS**
- **Linux (Ubuntu/CentOS/RHEL)**
- **macOS**

### Điểm quan trọng cần nhớ:

1. **API Endpoint chính:** `POST /api/events/raw` - Nhận log ở format CLEF
2. **Application Code:** Dùng query parameter `?applicationCode=EMR` để phân loại log
3. **MongoDB:** Cần cài đặt và chạy trước khi start API server
4. **Firewall:** Mở port 8103 (HTTP), 8104 (HTTPS), 27017 (MongoDB)
5. **Client Config:** Dùng `log4net.config` với `Seq.Client.Log4Net`
6. **Security:** Bật HTTPS, MongoDB authentication cho production
7. **Retention:** System tự động xóa log cũ sau 30 ngày

### Support và Tài liệu khác:

- **Quick Start:** Xem [QUICKSTART.md](QUICKSTART.md)
- **Application Filtering:** Xem [APPLICATION_FILTERING_GUIDE.md](APPLICATION_FILTERING_GUIDE.md)
- **API Documentation:** Truy cập Swagger tại `http://server:8103/swagger`
- **Dashboard:** Truy cập `http://server:8103`

### Next Steps:

1. Deploy MongoDB server
2. Deploy Log Monitoring API
3. Configure clients với log4net
4. Setup monitoring và backup
5. Optimize performance
6. Implement advanced features (authentication, alerting, etc.)

Chúc bạn triển khai thành công!
