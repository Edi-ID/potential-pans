#!/bin/bash
# ────────────────────────────────────────────────────────
#   ID VPN SCRIPT - SSH / SSH-WS / SSH-SSL MENU (ADDON)
#   Multi-port: 80, 8880, 8080, 2080, 2082 (nTLS) + 443 (TLS)
# ────────────────────────────────────────────────────────

SCRIPT_DIR="/etc/vpn-script"
source "$SCRIPT_DIR/lib.sh"

# ─── Helper tampilan Potato (echo/printf biasa, lebar total 58 kolom) ──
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

pm_setw() {   # $1 = lebar isi, $2 = indent
  PM_W="$1"; PM_IND="$(printf '%*s' "${2:-0}" '')"
  PM_BAR=""; local i
  for ((i = 0; i < PM_W + 2; i++)); do PM_BAR+="─"; done
}
pm_setw 54 0
pm_top() { printf '%s%b╭%s╮%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }
pm_mid() { printf '%s%b├%s┤%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }
pm_bot() { printf '%s%b╰%s╯%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }

pm_len() {    # panjang tampilan (tanpa kode warna)
  local plain
  plain=$(printf '%b' "$1" | sed 's/\x1b\[[0-9;]*m//g')
  printf '%s' "$plain" | LC_ALL=C.UTF-8 wc -m | tr -d ' '
}
pm_raw() {    # satu baris isi yang pasti muat
  local n pad
  n=$(pm_len "$1"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  pad=$((PM_W - n)); ((pad < 0)) && pad=0
  printf '%s%b│%b %b%*s %b│%b\n' "$PM_IND" "$PM_C" "$PM_N" "$1" "$pad" "" "$PM_C" "$PM_N"
}
pm_line() {   # isi box; terlalu panjang -> dipecah per kata, link/payload dicetak utuh
  local t="$1" n plain l
  n=$(pm_len "$t"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  if (( n <= PM_W )); then pm_raw "$t"; return; fi
  plain=$(printf '%b' "$t" | sed 's/\x1b\[[0-9;]*m//g')
  if [[ "$plain" == *"://"* || "$plain" == *"[crlf]"* || "$plain" != *" "* ]]; then
    printf '%s %b\n' "$PM_IND" "$t"       # link/payload: tanpa tepi supaya aman disalin
    return
  fi
  while IFS= read -r l; do pm_raw "$l"; done < <(python3 - "$PM_W" "$t" <<'PYW' 2>/dev/null || printf '%s\n' "$t"
import re, sys
w = int(sys.argv[1]); text = sys.argv[2].replace('\\033', '\x1b').replace('\\e', '\x1b')
esc = re.compile(r'\x1b\[[0-9;]*m')
lead = len(text) - len(text.lstrip(' '))
words, out, cur, cl, active = text.strip(' ').split(' '), [], ' ' * lead, lead, ''
for wd in words:
    vis = len(esc.sub('', wd))
    if cl + vis + (1 if cl > lead else 0) > w and cl > lead:
        out.append(cur + '\x1b[0m'); cur, cl = ' ' * lead + active, lead
    cur += (' ' if cl > lead else '') + wd; cl += vis + (1 if cl > lead else 0)
    for m in esc.findall(wd):
        active = '' if m == '\x1b[0m' else m
out.append(cur)
print('\n'.join(out))
PYW
)
}
pm_center() {
  local n padl
  n=$(pm_len "$1"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  padl=$(( (PM_W - n) / 2 )); ((padl < 0)) && padl=0
  pm_raw "$(printf '%*s' "$padl" '')$1"
}
pm_kv() {     # label nilai [warna]
  local lab val="$2" col="${3:-$PM_O}" max plain
  printf -v lab '%-13s' "$1"
  max=$((PM_W - 15))
  plain=$(printf '%b' "$val" | sed 's/\x1b\[[0-9;]*m//g')
  if [[ "$val" != *$'\033'* && "$val" != *'\033'* ]] && (( ${#plain} > max )); then val="${val:0:$((max - 1))}…"; fi
  pm_line "${PM_G}${lab}${PM_N}: ${col}${val}${PM_N}"
}
pm_dot() { [[ "$1" == "1" ]] && printf '%b●%b' "$PM_G" "$PM_N" || printf '%b○%b' "$PM_R" "$PM_N"; }
pm_num() {    # nomor label [warna]  -> "[NN] label" (nomor oranye, RED/DIM dihormati)
  local col="$PM_O"
  [[ "${3:-}" == "$PM_R" ]] && col="$PM_R"
  [[ "${3:-}" == "$PM_D" ]] && col="$PM_D"
  printf '%b[%s]%b %b%s%b' "$col" "$1" "$PM_N" "$PM_G" "$2" "$PM_N"
}
pm_2col() {   # dua sel (lebar 26 per sel)
  local n1 n2 p1 p2
  n1=$(pm_len "$1"); n2=$(pm_len "$2")
  p1=$((26 - n1)); ((p1 < 1)) && p1=1
  pm_line " ${1}$(printf '%*s' "$p1" '')${2}"
}
pm_dots_st() { [[ "$1" == "1" ]] && printf '%b● RUNNING%b' "$PM_G" "$PM_N" || printf '%b● STOPPED%b' "$PM_R" "$PM_N"; }
pm_prompt() { echo -ne "  ${PM_G}${PM_B}$1${PM_N} : "; }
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
  pad=$((26 - ${#num} - 3 - ${#label})); ((pad < 0)) && pad=0
  CELL="$(printf '%b[%s]%b %b%s%b%*s' "$col" "$num" "$PM_N" "$PM_G" "$label" "$PM_N" "$pad" '')"
}
pm_row2() {   # no1 label1 no2 label2 [warna-no1] [warna-no2]
  local c1
  pm_item "$1" "$2" "$5"; c1="$CELL"
  pm_item "$3" "$4" "$6"
  pm_line " ${c1}${CELL}"
}
pm_st() {     # label 1|0 -> "label  RUNNING/STOPPED" (lebar 26)
  local lab="$1" txt col pad
  if [[ "$2" == "1" ]]; then txt="RUNNING"; col="$PM_G"; else txt="STOPPED"; col="$PM_R"; fi
  pad=$((26 - ${#lab} - 9)); ((pad < 0)) && pad=0
  printf '%b%s%b  %b%s%b%*s' "$PM_G" "$lab" "$PM_N" "$col" "$txt" "$PM_N" "$pad" ''
}
pm_section() { pm_mid; pm_line " ${PM_C}${PM_B}$(printf '%s' "$1" | sed 's/^ *//')${PM_N}"; }
pm_head() { clear; pm_top; pm_center "${PM_B}$1${PM_N}"; pm_bot; }


sshws_addon_missing() {
  [[ ! -f /usr/local/bin/ws-dropbear || ! -f /usr/local/bin/ws-openssh ]] || ! is_service_installed stunnel4
}

sshws_offer_install() {
  clear
  pm_top
  pm_center "${WHITE}   FITUR SSH-WS / SSH-SSL BELUM DIINSTALL${NC}"
  pm_bot
  echo ""
  echo -e "  Fitur ini butuh komponen tambahan (stunnel4 + ws-dropbear/ws-openssh)."
  echo -e "  Instalasi bersifat aditif dan TIDAK mengubah/menghentikan"
  echo -e "  layanan VMess/VLess/Trojan/SS/Nginx/Dropbear yang sudah berjalan."
  echo ""
  echo -ne "  ${WHITE}Install sekarang? [Y/n]${NC}: "
  read -r c
  if [[ "$c" =~ ^[Nn]$ ]]; then
    bash "$SCRIPT_DIR/menu.sh"; return 1
  fi
  bash "$SCRIPT_DIR/addon/install-sshws.sh"
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk lanjut...${NC}"; read -r
  return 0
}

sshws_header() {
  clear
  local domain=$(get_domain)
  local count=$(count_ssh)
  local db_on=0 stunnel_on=0 wsd_on=0 wso_on=0
  systemctl is-active --quiet dropbear     && db_on=1
  systemctl is-active --quiet stunnel4     && stunnel_on=1
  systemctl is-active --quiet ws-dropbear  && wsd_on=1
  systemctl is-active --quiet ws-openssh   && wso_on=1

  pm_setw 54 0
  pm_top
  pm_center "${PM_B}SSH / SSH-WS / SSH-SSL${PM_N}"
  pm_mid
  pm_kv "Domain"       "$domain"
  pm_line " $(pm_st 'Dropbear' $db_on)$(pm_st 'Stunnel4' $stunnel_on)"
  pm_line " $(pm_st 'WS Dropbear' $wsd_on)$(pm_st 'WS OpenSSH' $wso_on)"
  pm_mid
  pm_kv "SSH Direct"   "442 / 109 / 143"
  pm_kv "SSH-SSL"      "$STUNNEL_SSL_PORT / ${HAPROXY_SSL_PORT:-444}"
  pm_kv "SSH-WS nTLS"  "80 / 8880 / 8080 / 2080 / 2082"
  pm_kv "SSH-WS TLS"   "443"
  pm_kv "Total Akun"   "$count akun"
  pm_bot
}

sshws_menu() {
  if sshws_addon_missing; then
    sshws_offer_install || return
  fi
  sshws_header
  pm_setw 54 0
  pm_top
  pm_row2 01 'Buat Akun'        02 'Info Akun'
  pm_row2 03 'Detail Koneksi'   04 'Hapus Akun' "$PM_O" "$PM_R"
  pm_row2 05 'Perpanjang Akun'  06 'List Semua Akun'
  pm_row2 07 'Diagnostic'       08 'Edit Limit & Kuota'
  pm_row2 09 'Lock Akun'        10 'Unlock Akun'
  pm_mid
  pm_line " ${PM_D}[00]${PM_N} ${PM_G}Kembali ke Menu Utama${PM_N}"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih [0-10]${PM_N} : "
  read -r choice

  case "$choice" in
    1) do_create_ssh ;;
    2) do_info_ssh ;;
    3) do_detail_ssh ;;
    4) do_delete_ssh ;;
    5) do_renew_ssh ;;
    6) do_list_ssh ;;
    7) bash "$SCRIPT_DIR/addon/sshws-pro.sh" diagnostic; echo -ne "  ${DIM}Tekan Enter...${NC}"; read -r; sshws_menu ;;
    8) do_edit_limit_ssh ;;
    9) lock-ssh; sshws_menu ;;
    10) unlock-ssh; sshws_menu ;;
    0) bash "$SCRIPT_DIR/menu.sh" ;;
    *) echo -e "  ${RED}[!] Pilihan tidak valid${NC}"; sleep 1; sshws_menu ;;
  esac
}

do_create_ssh() {
  sshws_header
  echo ""
  pm_top
  pm_center "${WHITE}BUAT AKUN SSH BARU${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username     ${NC}: "
  read -r username
  [[ -z "$username" ]] && { echo -e "  ${RED}[!] Username kosong!${NC}"; sleep 2; sshws_menu; return; }
  grep -q "^$username|" "$DB_SSH" 2>/dev/null && { echo -e "  ${RED}[!] Username sudah ada!${NC}"; sleep 2; sshws_menu; return; }

  echo -ne "  ${YELLOW}Password (kosongkan = random)${NC}: "
  read -r password

  echo -e "  ${WHITE}Tipe Akun${NC}: ${GREEN}[1]${NC} Reguler (hari)   ${YELLOW}[2]${NC} Trial (jam)"
  echo -ne "  ${WHITE} Pilih [1/2]${NC} [default: 1]: "
  read -r tipe; tipe="${tipe:-1}"

  local days=0 trial_hours=0
  if [[ "$tipe" == "2" ]]; then
    echo -ne "  ${YELLOW}Durasi trial (jam)${NC} [default: ${TRIAL_HOURS_DEFAULT:-1}]: "
    read -r trial_hours; trial_hours="${trial_hours:-${TRIAL_HOURS_DEFAULT:-1}}"
    [[ ! "$trial_hours" =~ ^[0-9]+$ ]] && trial_hours="${TRIAL_HOURS_DEFAULT:-1}"
  else
    echo -ne "  ${YELLOW}Masa aktif (hari)${NC}: "
    read -r days; days=${days:-30}
    [[ ! "$days" =~ ^[0-9]+$ ]] && { echo -e "  ${RED}[!] Harus angka!${NC}"; sleep 2; sshws_menu; return; }
  fi

  echo -ne "  ${YELLOW}Max Login (Device/IP)${NC} [default: ${SESSION_LIMIT_DEFAULT:-2}, 0=unlimited]: "
  read -r session_limit
  session_limit="${session_limit:-${SESSION_LIMIT_DEFAULT:-2}}"
  [[ ! "$session_limit" =~ ^[0-9]+$ ]] && session_limit="${SESSION_LIMIT_DEFAULT:-2}"

  echo -ne "  ${YELLOW}Limit Kuota (GB)${NC} [default: $(fmt_quota "$QUOTA_DEFAULT_MB"), 0=unlimited]: "
  read -r quota_gb
  local quota_mb
  if [[ -z "$quota_gb" ]]; then
    quota_mb="${QUOTA_DEFAULT_MB:-0}"
  elif [[ "$quota_gb" =~ ^[0-9]+$ ]]; then
    quota_mb=$(( quota_gb * 1024 ))
  else
    quota_mb="${QUOTA_DEFAULT_MB:-0}"
  fi

  local pass
  pass=$(create_ssh "$username" "$days" "$password" "$session_limit" "$quota_mb" "$trial_hours")
  local domain=$(get_domain)
  local exp masa_label
  if [[ "$trial_hours" -gt 0 ]]; then
    exp=$(get_ssh_info "$username" | cut -d'|' -f3)
    masa_label="Trial ${trial_hours} jam"
  else
    exp=$(get_exp_date "$days")
    masa_label="${days} hari"
  fi

  clear
  pm_top
  pm_line "${WHITE}           ✓  AKUN SSH BERHASIL DIBUAT${NC}"
  pm_mid
  pm_line "${YELLOW}Username        ${NC}: ${WHITE}$username${NC}"
  pm_line "${YELLOW}Password        ${NC}: ${WHITE}$pass${NC}"
  pm_line "${YELLOW}Domain/IP       ${NC}: ${WHITE}$domain${NC}"
  pm_line "${YELLOW}Expired         ${NC}: ${WHITE}$exp${NC} ($masa_label)"
  pm_line "${YELLOW}Max Login       ${NC}: ${WHITE}$(fmt_limit "$session_limit")${NC}"
  pm_line "${YELLOW}Limit Kuota     ${NC}: ${WHITE}$(fmt_quota "$quota_mb")${NC}"
  pm_mid
  pm_line "${WHITE}SSH Direct  ${NC}: port 442 / 109 / 143"
  pm_line "${WHITE}SSH-SSL     ${NC}: port $STUNNEL_SSL_PORT / ${HAPROXY_SSL_PORT:-444}  (SNI bebas, tanpa payload)"
  pm_line "${WHITE}SSH-WS nTLS ${NC}: port 80 / 8880 / 8080 / 2080 / 2082"
  pm_line "${WHITE}SSH-WS TLS  ${NC}: port 443"
  pm_line "${WHITE}Path        ${NC}: / (Dropbear)  atau  / (OpenSSH)"
  pm_bot
  echo -e "  ${YELLOW}Payload WS - Dropbear${NC}:"
  echo -e "  ${WHITE}$(ws_payload_string "$domain" "80" "/")${NC}"
  echo -e "  ${YELLOW}=== Salin Akun Cepat ===${NC}"
  echo -e "  Port 80 : $domain:80@$username:$pass"
  echo -e "  Port 443 : $domain:443@$username:$pass"
  echo -e "  ${YELLOW}Payload WS - OpenSSH${NC}:"
  echo -e "  ${WHITE}$(ws_payload_string "$domain" "80" "/")${NC}"
  # OpenVPN (akun SSH yang sama): tampilkan port & link download config kalau OpenVPN terpasang
  if [[ -f "$SCRIPT_DIR/menu/openvpn.sh" && -f /etc/openvpn/server/vpn-script-tcp.conf ]]; then
    echo -e "  ${YELLOW}OpenVPN${NC}: TCP / UDP / WS 80 / WS-TLS 443 (login sama dengan akun ini)"
    bash "$SCRIPT_DIR/menu/openvpn.sh" dl-link "$username" 2>/dev/null
  fi
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  sshws_menu
}

do_info_ssh() {
  sshws_header
  echo ""
  pm_top
  pm_center "${WHITE}INFO AKUN SSH${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username

  local info=$(get_ssh_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; sshws_menu; return; }

  local pass=$(echo "$info" | cut -d'|' -f2)
  local exp=$(echo "$info"  | cut -d'|' -f3)
  local created=$(echo "$info" | cut -d'|' -f4)
  local slimit=$(echo "$info" | cut -d'|' -f5)
  local quota_mb=$(echo "$info" | cut -d'|' -f6)
  slimit="${slimit:-${SESSION_LIMIT_DEFAULT:-2}}"
  quota_mb="${quota_mb:-0}"
  local active=$(pgrep -u "$username" 2>/dev/null | wc -l)
  local used_mb=$(get_ssh_usage_mb "$username")
  local remaining=$(days_until_exp "$exp")
  local sc="${GREEN}"; local st="AKTIF"
  [[ $remaining -lt 0 ]] && { sc="${RED}";     st="EXPIRED"; }
  [[ $remaining -le 3 && $remaining -ge 0 ]] && { sc="${YELLOW}"; st="SEGERA EXPIRED"; }
  is_quota_disabled "ssh" "$username" && { sc="${RED}"; st="SUSPENDED (kuota habis)"; }

  echo ""
  pm_top
  pm_line "${YELLOW}Username        ${NC}: ${WHITE}$username${NC}"
  pm_line "${YELLOW}Password        ${NC}: ${WHITE}$pass${NC}"
  pm_line "${YELLOW}Dibuat          ${NC}: ${WHITE}$created${NC}"
  pm_line "${YELLOW}Expired         ${NC}: ${WHITE}$exp${NC}"
  pm_line "${YELLOW}Sisa            ${NC}: ${WHITE}$remaining hari${NC}"
  pm_line "${YELLOW}Status          ${NC}: ${sc}● $st${NC}"
  pm_line "${YELLOW}Login Aktif     ${NC}: ${WHITE}$active${NC} / ${WHITE}$(fmt_limit "$slimit")${NC}"
  pm_line "${YELLOW}Kuota Terpakai  ${NC}: ${WHITE}$(fmt_quota "$used_mb")${NC} / ${WHITE}$(fmt_quota "$quota_mb")${NC}"
  pm_bot
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  sshws_menu
}

do_edit_limit_ssh() {
  sshws_header
  echo ""
  pm_top
  pm_center "${WHITE}EDIT MAX LOGIN & KUOTA${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username
  local info=$(get_ssh_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; sshws_menu; return; }

  local cur_slimit=$(echo "$info" | cut -d'|' -f5); cur_slimit="${cur_slimit:-${SESSION_LIMIT_DEFAULT:-2}}"
  local cur_quota=$(echo "$info" | cut -d'|' -f6); cur_quota="${cur_quota:-0}"

  echo -ne "  ${YELLOW}Max Login baru${NC} [saat ini: $(fmt_limit "$cur_slimit")]: "
  read -r new_slimit; new_slimit="${new_slimit:-$cur_slimit}"
  [[ ! "$new_slimit" =~ ^[0-9]+$ ]] && new_slimit="$cur_slimit"

  echo -ne "  ${YELLOW}Limit Kuota baru (GB)${NC} [saat ini: $(fmt_quota "$cur_quota")]: "
  read -r new_gb
  local new_quota
  if [[ -z "$new_gb" ]]; then
    new_quota="$cur_quota"
  elif [[ "$new_gb" =~ ^[0-9]+$ ]]; then
    new_quota=$(( new_gb * 1024 ))
  else
    new_quota="$cur_quota"
  fi

  edit_ssh_limits "$username" "$new_slimit" "$new_quota"
  echo -e "  ${GREEN}[✓] Limit '$username' diperbarui: sesi=$(fmt_limit "$new_slimit"), kuota=$(fmt_quota "$new_quota")${NC}"
  sleep 2
  sshws_menu
}

do_detail_ssh() {
  sshws_header
  echo ""
  pm_top
  pm_center "${WHITE}DETAIL KONEKSI SSH${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username

  local info=$(get_ssh_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; sshws_menu; return; }

  local pass=$(echo "$info" | cut -d'|' -f2)
  local exp=$(echo "$info"  | cut -d'|' -f3)
  local domain=$(get_domain)
  local ip=$(get_server_ip)

  clear
  pm_top
  pm_line "${WHITE}              ◈  DETAIL KONEKSI SSH  ◈${NC}"
  pm_mid
  pm_line "${YELLOW}Username${NC}: ${WHITE}$username${NC}   ${YELLOW}Password${NC}: ${WHITE}$pass${NC}   ${YELLOW}Expired${NC}: ${WHITE}$exp${NC}"
  pm_bot
  echo -e "  ${WHITE}[1] SSH Direct${NC}"
  echo -e "      Host: $domain ($ip)   Port: 442 / 109 / 143"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[2] SSH-SSL -> Dropbear (Stunnel4)${NC}"
  echo -e "      Host: $domain   Port: $STUNNEL_SSL_PORT   TLS: ON (SNI-only, tanpa payload)"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[2b] SSH-SSL -> OpenSSH (HAProxy, opsional)${NC}"
  echo -e "      Host: $domain   Port: ${HAPROXY_SSL_PORT:-444}   TLS: ON (SNI-only, tanpa payload — aktifkan di menu HAProxy)"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[3] SSH-WS (non-TLS) — Port 80${NC}"
  echo -e "      Host: $domain   Port: 80   Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "80")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[4] SSH-WS (non-TLS) — Port 8880${NC}"
  echo -e "      Host: $domain   Port: 8880  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "8880")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[5] SSH-WS (non-TLS) — Port 8080${NC}"
  echo -e "      Host: $domain   Port: 8080  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "8080")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[6] SSH-WS (non-TLS) — Port 2080${NC}"
  echo -e "      Host: $domain   Port: 2080  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "2080")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[7] SSH-WS (non-TLS) — Port 2082${NC}"
  echo -e "      Host: $domain   Port: 2082  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "2082")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[8] SSH-WS (TLS) — Port 443${NC}"
  echo -e "      Host: $domain   Port: 443  Path: /   TLS: ON"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "443" "/")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[9] SSH-WS-SSH (non-TLS, backend OpenSSH) — Port 80${NC}"
  echo -e "      Host: $domain   Port: 80   Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "80" "/")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[10] SSH-WS-SSH (non-TLS, backend OpenSSH) — Port 8880${NC}"
  echo -e "      Host: $domain   Port: 8880  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "8880" "/")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[11] SSH-WS-SSH (non-TLS, backend OpenSSH) — Port 8080${NC}"
  echo -e "      Host: $domain   Port: 8080  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "8080" "/")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[12] SSH-WS-SSH (non-TLS, backend OpenSSH) — Port 2080${NC}"
  echo -e "      Host: $domain   Port: 2080  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "2080" "/")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[13] SSH-WS-SSH (non-TLS, backend OpenSSH) — Port 2082${NC}"
  echo -e "      Host: $domain   Port: 2082  Path: /   TLS: OFF"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "2082" "/")${NC}"
  echo -e "${SLINE}"
  echo -e "  ${WHITE}[14] SSH-WS-SSH (TLS, backend OpenSSH) — Port 443${NC}"
  echo -e "      Host: $domain   Port: 443  Path: /   TLS: ON"
  echo -e "      Payload: ${YELLOW}$(ws_payload_string "$domain" "443" "/")${NC}"
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  sshws_menu
}

do_delete_ssh() {
  sshws_header
  echo ""
  pm_top
  pm_center "${RED}HAPUS AKUN SSH${NC}"
  pm_bot
  echo ""
  do_list_ssh_simple
  echo ""
  echo -ne "  ${YELLOW}Username yang dihapus${NC}: "; read -r username
  [[ -z "$(get_ssh_info "$username")" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; sshws_menu; return; }
  echo -ne "  ${RED}Konfirmasi hapus '$username'? [y/N]${NC}: "; read -r c
  [[ ! "$c" =~ ^[Yy]$ ]] && { echo -e "  ${YELLOW}Dibatalkan${NC}"; sleep 1; sshws_menu; return; }
  delete_ssh "$username"
  tg_notify "🗑️ <b>Akun SSH Dihapus Manual</b>

Username: <code>$username</code>
Domain: <code>$(get_domain)</code>"
  echo -e "  ${GREEN}[✓] Akun '$username' dihapus!${NC}"; sleep 2; sshws_menu
}

do_renew_ssh() {
  sshws_header
  echo ""
  pm_top
  pm_center "${YELLOW}PERPANJANG AKUN SSH${NC}"
  pm_bot
  echo ""
  do_list_ssh_simple
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username
  local info=$(get_ssh_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; sshws_menu; return; }
  local old_exp=$(echo "$info" | cut -d'|' -f3)
  echo -e "  ${YELLOW}Expired saat ini${NC}: ${WHITE}$old_exp${NC}"
  echo -ne "  ${YELLOW}Perpanjang (hari)${NC}: "; read -r days; days=${days:-30}
  renew_ssh "$username" "$days"
  echo -e "  ${GREEN}[✓] Diperpanjang hingga ${WHITE}$(get_exp_date "$days")${NC}"; sleep 2; sshws_menu
}

do_list_ssh_simple() {
  local count=0
  pm_top
  pm_line "$(printf "  ${CYAN}%-20s %-14s %-12s${NC}\n" "USERNAME" "PASSWORD" "EXPIRED")"
  pm_mid
  while IFS='|' read -r user pass exp created limit; do
    [[ -z "$user" ]] && continue
    local r=$(days_until_exp "$exp")
    local c="${WHITE}"
    [[ $r -lt 0 ]] && c="${RED}"
    [[ $r -le 3 && $r -ge 0 ]] && c="${YELLOW}"
    pm_line "$(printf "  ${c}%-20s %-14s %-12s${NC}\n" "$user" "$pass" "$exp")"
    ((count++))
  done < <(list_ssh)
  pm_mid
  pm_line "${YELLOW}Total${NC}: ${WHITE}$count akun${NC}"
  pm_bot
}

do_list_ssh() {
  clear
  pm_top
  pm_center "${WHITE}              ◈  DAFTAR AKUN SSH  ◈${NC}"
  pm_bot
  echo ""
  do_list_ssh_simple
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  sshws_menu
}

sshws_menu
