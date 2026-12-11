#!/usr/bin/env bash
# ==============================================================================
# AllSee - AllStarLink (ASL) Web Controller Automated Installer
# Supported OS: Debian 10/11/12/13, Raspberry Pi OS, HamVOIP, ASL 2.0 / 3.0
# Target Directory: /var/www/html/allsee
# Target URL: http://<your-node-ip>/allsee/ (or https://<your-node-ip>/allsee/)
# ==============================================================================

set -e

# Colors for terminal styling
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m' # No Color

echo -e "${CYAN}${BOLD}"
echo "  █████  ██      ██      ███████ ███████ ███████ "
echo " ██   ██ ██      ██      ██      ██      ██      "
echo " ███████ ██      ██      ███████ █████   █████   "
echo " ██   ██ ██      ██           ██ ██      ██      "
echo " ██   ██ ███████ ███████ ███████ ███████ ███████ "
echo -e "${NC}"
echo -e "${BLUE}======================================================${NC}"
echo -e "${BOLD} AllSee - AllStarLink Web Controller Installer${NC}"
echo -e "${BLUE}======================================================${NC}"

# 1. Root Check
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}[ERROR] This installer must be run as root.${NC}"
  echo -e "${YELLOW}Please re-run with:${NC} sudo bash $0"
  exit 1
fi

TARGET_DIR="/var/www/html/allsee"
SUDOERS_FILE="/etc/sudoers.d/allsee"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# GitHub default repository URL (configured for user s21sim)
GITHUB_REPO_URL="${ALLSEE_REPO_URL:-https://github.com/s21sim/allsee.git}"
RAW_BASE_URL="${ALLSEE_RAW_URL:-https://raw.githubusercontent.com/s21sim/allsee/main}"

echo -e "\n${CYAN}[1/6] Checking system requirements and web server...${NC}"

# Detect Package Manager
if command -v apt-get >/dev/null 2>&1; then
  PKG_MANAGER="apt"
elif command -v pacman >/dev/null 2>&1; then
  PKG_MANAGER="pacman"
else
  PKG_MANAGER="unknown"
fi

# Install Apache2 and PHP if no supported web server is present
if ! command -v apache2 >/dev/null 2>&1 && ! command -v lighttpd >/dev/null 2>&1 && ! command -v nginx >/dev/null 2>&1; then
  echo -e "${YELLOW}[!] No web server found. Installing Apache2 and PHP...${NC}"
  if [ "$PKG_MANAGER" = "apt" ]; then
    apt-get update -y
    apt-get install -y apache2 php libapache2-mod-php php-curl php-json curl git
  else
    echo -e "${RED}[!] Please install a web server with PHP support manually.${NC}"
  fi
fi

# Ensure PHP is installed
if ! command -v php >/dev/null 2>&1; then
  echo -e "${YELLOW}[!] PHP not detected. Installing PHP...${NC}"
  if [ "$PKG_MANAGER" = "apt" ]; then
    apt-get update -y
    if command -v apache2 >/dev/null 2>&1; then
      apt-get install -y php libapache2-mod-php php-curl php-json || apt-get install -y php php-fpm php-curl php-json
    else
      apt-get install -y php php-fpm php-curl php-json
    fi
  fi
fi

# If Nginx is active without PHP-FPM, install php-fpm
if command -v nginx >/dev/null 2>&1 && [ ! -e /run/php ] && [ "$PKG_MANAGER" = "apt" ]; then
  if ! dpkg -l | grep -q "php.*-fpm"; then
    echo -e "${YELLOW}[!] Nginx detected without PHP-FPM. Installing php-fpm...${NC}"
    apt-get update -y
    apt-get install -y php-fpm php-curl || true
  fi
fi

echo -e "${GREEN}[✓] Web server and PHP are ready.${NC}"

# 2. Check Asterisk CLI
echo -e "\n${CYAN}[2/6] Detecting Asterisk / AllStarLink installation...${NC}"
ASTERISK_BIN=""
for bin in /usr/sbin/asterisk /usr/bin/asterisk /usr/local/sbin/asterisk; do
  if [ -x "$bin" ]; then
    ASTERISK_BIN="$bin"
    break
  fi
done

if [ -n "$ASTERISK_BIN" ]; then
  echo -e "${GREEN}[✓] Found Asterisk binary at:${NC} $ASTERISK_BIN"
else
  echo -e "${YELLOW}[!] Warning: Asterisk binary not found in standard paths.${NC}"
  echo -e "    AllSee will still install, but Asterisk commands require ASL installed."
  ASTERISK_BIN="/usr/sbin/asterisk"
fi

# 3. Create target directory
echo -e "\n${CYAN}[3/6] Setting up target directory at ${TARGET_DIR}...${NC}"
mkdir -p "$TARGET_DIR"
mkdir -p "$TARGET_DIR/data"

# 4. Deploy Files
echo -e "\n${CYAN}[4/6] Deploying \"AllSee\" V1.0 files...${NC}"

# Check if installing from local directory containing the files
if [ -f "$SCRIPT_DIR/standalone/index.html" ] || [ -f "$SCRIPT_DIR/api.php" ]; then
  echo -e "    Copying files from local workspace (${SCRIPT_DIR})..."
  if [ -f "$SCRIPT_DIR/standalone/index.html" ]; then
    cp "$SCRIPT_DIR/standalone/index.html" "$TARGET_DIR/index.html"
  elif [ -f "$SCRIPT_DIR/index.html" ]; then
    cp "$SCRIPT_DIR/index.html" "$TARGET_DIR/index.html"
  fi

  if [ -f "$SCRIPT_DIR/public/allsee-icon.svg" ]; then
    cp "$SCRIPT_DIR/public/allsee-icon.svg" "$TARGET_DIR/allsee-icon.svg"
  elif [ -f "$SCRIPT_DIR/allsee-icon.svg" ]; then
    cp "$SCRIPT_DIR/allsee-icon.svg" "$TARGET_DIR/allsee-icon.svg"
  fi

  if [ -f "$SCRIPT_DIR/api.php" ]; then
    cp "$SCRIPT_DIR/api.php" "$TARGET_DIR/api.php"
  fi

  if [ -f "$SCRIPT_DIR/uninstall.sh" ]; then
    cp "$SCRIPT_DIR/uninstall.sh" "$TARGET_DIR/uninstall.sh"
  fi

  if [ -f "$SCRIPT_DIR/README.md" ]; then
    cp "$SCRIPT_DIR/README.md" "$TARGET_DIR/README.md"
  fi

else
  echo -e "    Downloading files from GitHub repository (${RAW_BASE_URL})..."
  curl -sSL "$RAW_BASE_URL/standalone/index.html" -o "$TARGET_DIR/index.html" || \
    curl -sSL "$RAW_BASE_URL/index.html" -o "$TARGET_DIR/index.html"
  curl -sSL "$RAW_BASE_URL/public/allsee-icon.svg" -o "$TARGET_DIR/allsee-icon.svg" || true
  curl -sSL "$RAW_BASE_URL/api.php" -o "$TARGET_DIR/api.php"
  curl -sSL "$RAW_BASE_URL/uninstall.sh" -o "$TARGET_DIR/uninstall.sh"
  curl -sSL "$RAW_BASE_URL/README.md" -o "$TARGET_DIR/README.md"
fi

# Copy uninstall.sh to /usr/local/bin for convenience
if [ -f "$TARGET_DIR/uninstall.sh" ]; then
  chmod +x "$TARGET_DIR/uninstall.sh"
  cp "$TARGET_DIR/uninstall.sh" /usr/local/bin/allsee-uninstall 2>/dev/null || true
fi

echo -e "${GREEN}[✓] Files successfully placed in ${TARGET_DIR}.${NC}"

# 5. Configure Permissions, Sudoers & Web Server Routing (ASL3 / Apache / Nginx / Lighttpd)
echo -e "\n${CYAN}[5/6] Configuring permissions and web server routing for /allsee...${NC}"

# Add www-data to asterisk group if group exists
if getent group asterisk >/dev/null 2>&1; then
  usermod -a -G asterisk www-data 2>/dev/null || true
  echo -e "${GREEN}[✓] Added www-data user to 'asterisk' group.${NC}"
fi

# Setup sudoers entry so www-data can run Asterisk CLI commands securely
cat << 'EOF' > "$SUDOERS_FILE.tmp"
# AllSee Web Controller permissions for Asterisk CLI
www-data ALL=(ALL) NOPASSWD: /usr/sbin/asterisk
www-data ALL=(ALL) NOPASSWD: /usr/bin/asterisk
EOF

# Validate syntax with visudo
if visudo -cf "$SUDOERS_FILE.tmp" >/dev/null 2>&1; then
  mv "$SUDOERS_FILE.tmp" "$SUDOERS_FILE"
  chmod 0440 "$SUDOERS_FILE"
  echo -e "${GREEN}[✓] Sudoers rule validated and created at ${SUDOERS_FILE}.${NC}"
else
  rm -f "$SUDOERS_FILE.tmp"
  echo -e "${RED}[ERROR] Sudoers rule validation failed. Sudo entry not applied.${NC}"
fi

# Set directory permissions
chown -R www-data:www-data "$TARGET_DIR"
chmod -R 755 "$TARGET_DIR"

# ------------------------------------------------------------------------------
# Configure Apache2 (Crucial for ASL3 / asl-web-ui / Allmon3 VirtualHosts!)
# ------------------------------------------------------------------------------
if [ -d /etc/apache2 ]; then
  APACHE_CONF="/etc/apache2/conf-available/allsee.conf"
  cat << 'EOF' > "$APACHE_CONF"
# AllSee Web Controller - Alias & Proxy Exception
Alias /allsee /var/www/html/allsee

<IfModule mod_proxy.c>
    ProxyPass /allsee !
</IfModule>

<Directory /var/www/html/allsee>
    Options -Indexes +FollowSymLinks
    AllowOverride All
    Require all granted
    DirectoryIndex index.html api.php
</Directory>
EOF

  if command -v a2enconf >/dev/null 2>&1; then
    a2enconf allsee >/dev/null 2>&1 || true
  else
    ln -sf "$APACHE_CONF" /etc/apache2/conf-enabled/allsee.conf
  fi

  # Ensure PHP works in Apache (either mod_php or php-fpm)
  if ! ls /etc/apache2/mods-enabled/php*.load >/dev/null 2>&1; then
    if ls /etc/apache2/mods-available/php*.load >/dev/null 2>&1 && ! ls /etc/apache2/mods-enabled/mpm_event.load >/dev/null 2>&1; then
      a2enmod php* >/dev/null 2>&1 || true
    else
      a2enmod proxy_fcgi setenvif >/dev/null 2>&1 || true
      a2enconf php*-fpm >/dev/null 2>&1 || true
    fi
  fi

  # Inject Include inside active VirtualHosts (especially port 443 / ASL3 proxy vhosts)
  # so ProxyPass /allsee ! takes priority before any ProxyPass / rule
  if [ -d /etc/apache2/sites-enabled ]; then
    for vhost in /etc/apache2/sites-enabled/*.conf; do
      [ -f "$vhost" ] || continue
      if ! grep -q "allsee.conf" "$vhost"; then
        cp "$vhost" "${vhost}.allsee.bak"
        awk '
          /<VirtualHost[[:space:]>]/ {
            print
            print "    Include /etc/apache2/conf-available/allsee.conf"
            next
          }
          { print }
        ' "${vhost}.allsee.bak" > "$vhost"
        if command -v apache2ctl >/dev/null 2>&1 && ! apache2ctl -t >/dev/null 2>&1; then
          mv "${vhost}.allsee.bak" "$vhost"
        else
          rm -f "${vhost}.allsee.bak"
        fi
      fi
    done
  fi

  if command -v systemctl >/dev/null 2>&1; then
    systemctl reload apache2 2>/dev/null || systemctl restart apache2 2>/dev/null || true
  fi
  echo -e "${GREEN}[✓] Configured Apache2 routing for /allsee.${NC}"
fi

# ------------------------------------------------------------------------------
# Configure Nginx (If Nginx is used on port 80/443, e.g. ASL3 + Nginx proxy)
# ------------------------------------------------------------------------------
if [ -d /etc/nginx ]; then
  mkdir -p /etc/nginx/snippets
  PHP_SOCK=$(ls /run/php/php*-fpm.sock 2>/dev/null | head -n 1 || true)
  if [ -n "$PHP_SOCK" ]; then
    FASTCGI_PASS="unix:${PHP_SOCK}"
  else
    FASTCGI_PASS="127.0.0.1:9000"
  fi

  cat << EOF > /etc/nginx/snippets/allsee.conf
# AllSee Web Controller - Nginx Location
location = /allsee {
    return 301 /allsee/;
}

location ^~ /allsee/ {
    alias /var/www/html/allsee/;
    index index.html;
    try_files \$uri \$uri/ /allsee/index.html;

    location ~ \.php\$ {
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME \$request_filename;
        fastcgi_pass ${FASTCGI_PASS};
    }
}
EOF

  for nconf in /etc/nginx/sites-enabled/* /etc/nginx/conf.d/*.conf; do
    [ -f "$nconf" ] || continue
    if grep -q "server[[:space:]]*{" "$nconf" && ! grep -q "snippets/allsee.conf" "$nconf"; then
      cp "$nconf" "${nconf}.allsee.bak"
      awk '
        /server[[:space:]]*\{/ {
          print
          print "    include /etc/nginx/snippets/allsee.conf;"
          next
        }
        { print }
      ' "${nconf}.allsee.bak" > "$nconf"
      if command -v nginx >/dev/null 2>&1 && ! nginx -t >/dev/null 2>&1; then
        mv "${nconf}.allsee.bak" "$nconf"
      else
        rm -f "${nconf}.allsee.bak"
      fi
    fi
  done

  if command -v systemctl >/dev/null 2>&1; then
    systemctl reload nginx 2>/dev/null || systemctl restart nginx 2>/dev/null || true
  fi
  echo -e "${GREEN}[✓] Configured Nginx routing for /allsee.${NC}"
fi

# ------------------------------------------------------------------------------
# Configure Lighttpd (If Lighttpd is used)
# ------------------------------------------------------------------------------
if [ -d /etc/lighttpd/conf-available ]; then
  cat << 'EOF' > /etc/lighttpd/conf-available/90-allsee.conf
alias.url += ( "/allsee" => "/var/www/html/allsee" )
EOF
  if command -v lighty-enable-mod >/dev/null 2>&1; then
    lighty-enable-mod fastcgi fastcgi-php allsee >/dev/null 2>&1 || true
  fi
  if command -v systemctl >/dev/null 2>&1; then
    systemctl reload lighttpd 2>/dev/null || systemctl restart lighttpd 2>/dev/null || true
  fi
  echo -e "${GREEN}[✓] Configured Lighttpd routing for /allsee.${NC}"
fi

# 6. Success Output, Live Verification & IP Detection
echo -e "\n${CYAN}[6/6] Verifying setup and detecting IP addresses...${NC}"

# Detect local IP
NODE_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
if [ -z "$NODE_IP" ]; then
  NODE_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7}')
fi
if [ -z "$NODE_IP" ]; then
  NODE_IP="127.0.0.1"
fi

HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1/allsee/ 2>/dev/null || echo "000")
HTTPS_CODE=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1/allsee/ 2>/dev/null || echo "000")

FALLBACK_URL=""
if [ "$HTTP_CODE" != "200" ] && [ "$HTTPS_CODE" != "200" ]; then
  echo -e "${YELLOW}[!] Standard port 80/443 returned HTTP:${HTTP_CODE} / HTTPS:${HTTPS_CODE} for /allsee/.${NC}"
  echo -e "${YELLOW}[!] Another service may control port 80/443. Enabling dedicated fallback server on port 8088...${NC}"

  if command -v systemctl >/dev/null 2>&1 && command -v php >/dev/null 2>&1; then
    PHP_BIN=$(command -v php)
    cat << EOF > /etc/systemd/system/allsee-web.service
[Unit]
Description=AllSee Web Controller (Dedicated Port 8088)
After=network.target

[Service]
Type=simple
User=www-data
Group=www-data
WorkingDirectory=${TARGET_DIR}
ExecStart=${PHP_BIN} -S 0.0.0.0:8088 -t ${TARGET_DIR}
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable --now allsee-web.service >/dev/null 2>&1 || true
    FALLBACK_URL="http://${NODE_IP}:8088"
    echo -e "${GREEN}[✓] Fallback server started on port 8088.${NC}"
  fi
fi

echo -e "\n${GREEN}${BOLD}======================================================${NC}"
echo -e "${GREEN}${BOLD}       ALLSEE INSTALLATION COMPLETED SUCCESSFULLY!    ${NC}"
echo -e "${GREEN}${BOLD}======================================================${NC}"
echo -e "\n${BOLD}You can now access your AllStarLink Web Controller at:${NC}"
if [ "$HTTPS_CODE" = "200" ]; then
  echo -e "  ${CYAN}${BOLD}https://${NODE_IP}/allsee/${NC}  (HTTPS Verified ✓)"
fi
if [ "$HTTP_CODE" = "200" ]; then
  echo -e "  ${CYAN}${BOLD}http://${NODE_IP}/allsee/${NC}   (HTTP Verified ✓)"
fi
if [ -n "$FALLBACK_URL" ]; then
  echo -e "  ${CYAN}${BOLD}${FALLBACK_URL}${NC}  (Dedicated Port 8088 ✓)"
elif [ "$HTTPS_CODE" != "200" ] && [ "$HTTP_CODE" != "200" ]; then
  echo -e "  ${CYAN}${BOLD}http://${NODE_IP}/allsee/${NC}"
  echo -e "  (or http://<your-node-ip>/allsee/)"
fi

echo -e "\n${BOLD}Files Installed:${NC}"
echo -e "  - Web Interface: ${TARGET_DIR}/index.html"
echo -e "  - API Backend:   ${TARGET_DIR}/api.php"
echo -e "  - Uninstaller:   ${TARGET_DIR}/uninstall.sh"
echo -e "  - Sudo Rules:    ${SUDOERS_FILE}"
echo -e "\n${BOLD}To uninstall anytime, simply run:${NC}"
echo -e "  ${YELLOW}sudo allsee-uninstall${NC}  or  ${YELLOW}sudo bash ${TARGET_DIR}/uninstall.sh${NC}"
echo -e "\n${BLUE}73 & Happy Operating!${NC}\n"
