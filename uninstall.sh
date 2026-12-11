#!/usr/bin/env bash
# ==============================================================================
# AllSee - AllStarLink (ASL) Web Controller Uninstaller
# Completely removes AllSee web files, configs, and Asterisk sudo permissions.
# ==============================================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${RED}${BOLD}======================================================${NC}"
echo -e "${RED}${BOLD}        AllSee Uninstaller (AllStarLink Controller)    ${NC}"
echo -e "${RED}${BOLD}======================================================${NC}"

# Root check
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}[ERROR] This uninstaller must be run as root.${NC}"
  echo -e "${YELLOW}Please re-run with:${NC} sudo bash $0"
  exit 1
fi

# Check arguments
FORCE=false
for arg in "$@"; do
  if [ "$arg" = "-y" ] || [ "$arg" = "--force" ] || [ "$arg" = "-f" ] || [ "$arg" = "yes" ]; then
    FORCE=true
    break
  fi
done

# Non-interactive terminal detection (e.g. curl ... | sudo bash)
if [ ! -t 0 ] && [ "$FORCE" = false ]; then
  # If piped from curl without -y, check if /dev/tty is available
  if [ -e /dev/tty ]; then
    echo -e "${YELLOW}This will completely remove:${NC}"
    echo "  - /var/www/html/allsee directory"
    echo "  - /var/www/allsee directory (if present)"
    echo "  - /etc/sudoers.d/allsee permission file"
    echo "  - /usr/local/bin/allsee-uninstall command"
    echo ""
    read -r -p "Are you sure you want to proceed with uninstallation? [y/N]: " response </dev/tty
    case "$response" in
      [yY][eE][sS]|[yY])
        ;;
      *)
        echo -e "${CYAN}Uninstallation cancelled. Nothing was modified.${NC}"
        exit 0
        ;;
    esac
  else
    # Auto-confirm in non-interactive environments
    FORCE=true
  fi
elif [ "$FORCE" = false ]; then
  echo -e "${YELLOW}This will completely remove:${NC}"
  echo "  - /var/www/html/allsee directory"
  echo "  - /var/www/allsee directory (if present)"
  echo "  - /etc/sudoers.d/allsee permission file"
  echo "  - /usr/local/bin/allsee-uninstall command"
  echo ""
  read -r -p "Are you sure you want to proceed with uninstallation? [y/N]: " response
  case "$response" in
    [yY][eE][sS]|[yY])
      ;;
    *)
      echo -e "${CYAN}Uninstallation cancelled. Nothing was modified.${NC}"
      exit 0
      ;;
  esac
fi

echo -e "\n${CYAN}Removing AllSee files and configurations...${NC}"

# 1. Remove web directories
for dir in /var/www/html/allsee /var/www/allsee; do
  if [ -d "$dir" ] || [ -L "$dir" ]; then
    rm -rf "$dir"
    echo -e "${GREEN}[✓] Removed $dir directory.${NC}"
  fi
done

# 2. Remove sudoers rule
for sudo_file in /etc/sudoers.d/allsee /etc/sudoers.d/allsee.tmp; do
  if [ -f "$sudo_file" ]; then
    rm -f "$sudo_file"
    echo -e "${GREEN}[✓] Removed $sudo_file permissions.${NC}"
  fi
done

# 3. Remove command binaries & symlinks
for bin_file in /usr/local/bin/allsee-uninstall /usr/bin/allsee-uninstall; do
  if [ -f "$bin_file" ] || [ -L "$bin_file" ]; then
    rm -f "$bin_file"
    echo -e "${GREEN}[✓] Removed $bin_file.${NC}"
  fi
done

# 4. Reload web servers gracefully
if command -v systemctl >/dev/null 2>&1; then
  systemctl reload apache2 2>/dev/null || true
  systemctl reload lighttpd 2>/dev/null || true
  systemctl reload nginx 2>/dev/null || true
fi

echo -e "\n${GREEN}${BOLD}AllSee has been completely and cleanly removed from this server.${NC}\n"
exit 0
