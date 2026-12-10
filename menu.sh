#!/bin/bash
# ============================================================
#   ID TUNNEL VPN MANAGER — PRO EDITIONS  (tampilan gaya Potato)
# ============================================================

SCRIPT_DIR="/etc/vpn-script"
source "$SCRIPT_DIR/lib.sh"

# ─── Helper tampilan (echo/printf biasa, lebar total 58 kolom) ──
PM_C='\033[0;36m'          # cyan  : garis box
PM_G='\033[0;32m'          # hijau : teks utama
PM_O='\033[38;5;208m'      # oranye: angka / nilai penting
PM_Y='\033[1;33m'          # kuning
PM_R='\033[0;31m'          # merah
PM_D='\033[2m'             # redup
PM_B='\033[1m'
PM_N='\033[0m'
PM_W=54                     # lebar isi (di dalam │ ... │)
PM_IND=""                   # indent box
IZIN_LOCAL="${IZIN_FILE:-$SCRIPT_DIR/izin.txt}"

pm_setw() {   # $1 = lebar isi, $2 = indent
  PM_W="$1"; PM_IND="$(printf '%*s' "${2:-0}" '')"
  PM_BAR=""; local i
  for ((i = 0; i < PM_W + 2; i++)); do PM_BAR+="─"; done
}
pm_top() { printf '%s%b╭%s╮%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }
pm_mid() { printf '%s%b├%s┤%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }
pm_bot() { printf '%s%b╰%s╯%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }

pm_len() {    # panjang tampilan (tanpa kode warna)
  local plain
  plain=$(printf '%b' "$1" | sed 's/\x1b\[[0-9;]*m//g')
  printf '%s' "$plain" | LC_ALL=C.UTF-8 wc -m | tr -d ' '
}
pm_line() {   # satu baris isi, dipadatkan sampai lebar box
  local n pad
  n=$(pm_len "$1"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  pad=$((PM_W - n)); ((pad < 0)) && pad=0
  printf '%s%b│%b %b%*s %b│%b\n' "$PM_IND" "$PM_C" "$PM_N" "$1" "$pad" "" "$PM_C" "$PM_N"
}
pm_center() {
  local n padl
  n=$(pm_len "$1"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  padl=$(( (PM_W - n) / 2 )); ((padl < 0)) && padl=0
  pm_line "$(printf '%*s' "$padl" '')$1"
}
pm_kv() {     # label nilai [warna]
  local lab val="$2" col="${3:-$PM_O}" max
  printf -v lab '%-13s' "$1"
  max=$((PM_W - 15))
  (( ${#val} > max )) && val="${val:0:$((max - 1))}…"
  pm_line "${PM_G}${lab}${PM_N}: ${col}${val}${PM_N}"
}
pm_dot() { [[ "$1" == "1" ]] && printf '%b●%b' "$PM_G" "$PM_N" || printf '%b○%b' "$PM_R" "$PM_N"; }
pm_bar() {    # persen -> bar 8 kotak
  local pct="${1:-0}" f i b=""
  [[ "$pct" =~ ^[0-9]+$ ]] || { printf 'n/a'; return; }
  f=$((pct * 8 / 100)); ((f > 8)) && f=8
  for ((i = 0; i < 8; i++)); do ((i < f)) && b+="#" || b+="."; done
  printf '%s' "$b"
}
pm_item() {   # nomor label [warna-nomor]  -> isi ke $CELL (lebar 26)
  local num="$1" label="$2" col="${3:-$PM_O}" pad
  if [[ -z "$num" ]]; then CELL="$(printf '%26s' '')"; return; fi
  pad=$((26 - 5 - ${#label})); ((pad < 0)) && pad=0
  CELL="$(printf '%b[%s]%b %b%s%b%*s' "$col" "$num" "$PM_N" "$PM_G" "$label" "$PM_N" "$pad" '')"
}
pm_row2() {   # no1 label1 no2 label2 [warna-no1] [warna-no2]
  local c1
  pm_item "$1" "$2" "$5"; c1="$CELL"
  pm_item "$3" "$4" "$6"
  pm_line " ${c1}${CELL}"
}

# Data izin dari file lokal /etc/vpn-script/izin.txt (kosong -> "-")
pm_izin() {   # $1 = IP VPS  -> PM_ORDER, PM_EXPIRY
  PM_ORDER="-"; PM_EXPIRY="-"
  [[ -s "$IZIN_LOCAL" ]] || return 0
  local line n exp exp_s today_s d
  n=$(awk 'NF>=3 && $1 !~ /^#/' "$IZIN_LOCAL" 2>/dev/null | wc -l)
  line=$(awk -v ip="$1" 'NF>=3 && $1 !~ /^#/ && $1==ip {print; exit}' "$IZIN_LOCAL" 2>/dev/null | tr -d '\r')
  [[ -z "$line" && "$n" -eq 1 ]] && line=$(awk 'NF>=3 && $1 !~ /^#/ {print; exit}' "$IZIN_LOCAL" | tr -d '\r')
  [[ -z "$line" ]] && return 0
  PM_ORDER=$(awk '{ s=$2; for (i=3; i<NF; i++) s=s" "$i; print s }' <<< "$line")
  exp=$(awk '{print $NF}' <<< "$line")
  if [[ "$exp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && exp_s=$(date -d "$exp" +%s 2>/dev/null); then
    today_s=$(date -d "$(date +%F)" +%s)
    d=$(( (exp_s - today_s) / 86400 ))
    if (( d < 0 )); then PM_EXPIRY="Expired"; else PM_EXPIRY="${d} Days"; fi
  fi
}

show_header() {
  clear
  local domain=$(get_domain)
  local ip=$(get_server_ip)
  local os=$(get_os_info)
  local mem=$(get_mem_usage)
  local disk=$(get_disk_usage)
  local uptime=$(get_uptime)
  local load=$(get_load_avg)
  local cpu_cores=$(get_cpu_cores)
  local vmess_count=$(count_vmess)
  local vless_count=$(count_vless)
  local trojan_count=$(count_trojan)
  local ss_count=$(count_ss)
  local ssh_count=$(count_ssh)
  local total_akun=$((vmess_count + vless_count + trojan_count + ss_count + ssh_count))

  local mem_pct=$(echo "$mem" | grep -oP '\d+(?=%\))')
  local disk_pct=$(echo "$disk" | grep -oP '\d+(?=%\))')

  local xray_on=0 nginx_on=0 db_on=0 stunnel_on=0 haproxy_on=0
  systemctl is-active --quiet xray     && xray_on=1
  systemctl is-active --quiet nginx    && nginx_on=1
  systemctl is-active --quiet dropbear && db_on=1
  systemctl is-active --quiet stunnel4 2>/dev/null && stunnel_on=1
  systemctl is-active --quiet haproxy  2>/dev/null && haproxy_on=1

  local mux_badge="nonaktif" mux_col="$PM_D"
  [[ -f "$SCRIPT_DIR/.multiplex-443-active" ]] && { mux_badge="aktif"; mux_col="$PM_G"; }

  # Aktif hanya kalau Token DAN Chat ID sama-sama sudah diisi (file .pro-config
  # sudah ada sejak install, jadi keberadaan file bukan tanda bot aktif).
  local pro_badge="belum di-setup" pro_col="$PM_D"
  if [[ -n "$TELEGRAM_BOT_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]]; then
    pro_badge="aktif"; pro_col="$PM_G"
  elif [[ -n "$TELEGRAM_BOT_TOKEN" || -n "$TELEGRAM_CHAT_ID" ]]; then
    pro_badge="belum lengkap"; pro_col="$PM_Y"
  fi

  pm_izin "$ip"

  pm_setw 54 0
  pm_top
  pm_center "${PM_B}ID TUNNEL VPN MANAGER${PM_N}"
  pm_mid
  pm_kv "Domain"       "$domain"
  pm_kv "IP VPS"       "$ip"
  pm_kv "OS"           "$os"
  pm_kv "Uptime"       "$uptime"
  pm_kv "Load Average" "$load"
  pm_mid
  pm_kv "RAM"  "$(pm_bar "$mem_pct") ${mem}"
  pm_kv "Disk" "$(pm_bar "$disk_pct") ${disk}"
  pm_kv "CPU"  "${cpu_cores} core"
  pm_mid
  pm_line " $(pm_dot $xray_on) ${PM_G}Xray${PM_N}      $(pm_dot $nginx_on) ${PM_G}Nginx${PM_N}      $(pm_dot $db_on) ${PM_G}Dropbear${PM_N}"
  pm_line " $(pm_dot $stunnel_on) ${PM_G}Stunnel4${PM_N}   $(pm_dot $haproxy_on) ${PM_G}HAProxy${PM_N}"
  pm_mid
  pm_kv "Multiplex 443" "$mux_badge" "$mux_col"
  pm_kv "Fitur bot"     "$pro_badge" "$pro_col"
  pm_mid
  pm_line "${PM_O}${PM_B}${total_akun}${PM_N} ${PM_G}akun aktif${PM_N}"
  pm_line "${PM_D}VMess ${vmess_count} · VLess ${vless_count} · Trojan ${trojan_count} · SS ${ss_count} · SSH ${ssh_count}${PM_N}"
  pm_bot

  pm_setw 36 6
  pm_top
  pm_kv "Version"     "ID Tunnel"
  pm_kv "Order By"    "$PM_ORDER"
  pm_kv "Client Name" "$ip"
  pm_kv "Expiry In"   "$PM_EXPIRY"
  pm_bot
}

main_menu() {
  show_header
  pm_setw 54 0
  pm_top
  pm_center "${PM_B}MENU UTAMA${PM_N}"
  pm_mid
  pm_line " ${PM_C}${PM_B}PROTOKOL${PM_N}"
  pm_row2 01 'SSH / SSH-WS'  02 'VMess WS'
  pm_row2 03 'VLess WS'      04 'Trojan WS/gRPC'
  pm_row2 05 'Shadowsocks'   ""  ''
  pm_mid
  pm_line " ${PM_C}${PM_B}SISTEM${PM_N}"
  pm_row2 06 'Nginx'            07 'Dropbear'
  pm_row2 08 'HAProxy SSL'      09 'Change Domain'
  pm_row2 10 'Update Script'    11 'Status Layanan'
  pm_row2 12 'System Info'      13 'Bot Telegram'
  pm_row2 14 'Update Panel Web' 15 'BBR & IPv6'
  pm_row2 16 'OpenVPN'          17 'Keamanan'
  pm_row2 18 'Monitor & Tools'  19 'Backup & Restore'
  pm_mid
  pm_line " ${PM_C}${PM_B}LAINNYA${PM_N}"
  pm_row2 20 'Uninstall' 21 'Web Panel' "$PM_R"
  pm_row2 22 'Rebuild OS VPS' 00 'Exit' "$PM_R" "$PM_D"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih menu [0-22]${PM_N} : "
  read -r choice

  case "$choice" in
    1) bash $SCRIPT_DIR/menu/sshws.sh ;;
    2) bash $SCRIPT_DIR/menu/vmess.sh ;;
    3) bash $SCRIPT_DIR/menu/vless.sh ;;
    4) bash $SCRIPT_DIR/menu/trojan.sh ;;
    5) bash $SCRIPT_DIR/menu/ss.sh ;;
    6) bash $SCRIPT_DIR/menu/nginx.sh ;;
    7) bash $SCRIPT_DIR/menu/dropbear.sh ;;
    8) bash $SCRIPT_DIR/menu/haproxy.sh ;;
    9) bash $SCRIPT_DIR/menu/changedomain.sh ;;
    10) bash $SCRIPT_DIR/menu/update.sh ;;
    11) bash $SCRIPT_DIR/menu/services.sh ;;
    12) bash $SCRIPT_DIR/menu/sysinfo.sh ;;
    13) bash $SCRIPT_DIR/menu/telegram.sh ;;
    14) if command -v vpn-update >/dev/null 2>&1; then vpn-update; else echo -e "  ${RED}[!] vpn-update belum terpasang${NC}"; sleep 2; fi; main_menu ;;
    15) bash $SCRIPT_DIR/menu/bbr.sh ;;
    16) bash $SCRIPT_DIR/menu/openvpn.sh ;;
    17) bash $SCRIPT_DIR/menu/security.sh ;;
    18) bash $SCRIPT_DIR/menu/tools.sh ;;
    19) bash $SCRIPT_DIR/menu/backup.sh ;;
    20) bash $SCRIPT_DIR/menu/uninstall.sh ;;
    21) bash $SCRIPT_DIR/menu/panel.sh ;;
    22) bash $SCRIPT_DIR/menu/rebuild.sh ;;
    0) clear; exit 0 ;;
    *) echo -e "${RED}[!] Pilihan tidak valid!${NC}"; sleep 1; main_menu ;;
  esac
}

check_izin
main_menu
