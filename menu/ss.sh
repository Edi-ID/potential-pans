#!/bin/bash
# ────────────────────────────────────────────────────────
#   ID VPN SCRIPT - SHADOWSOCKS MENU
# ────────────────────────────────────────────────────────

SCRIPT_DIR="/etc/vpn-script"
source "$SCRIPT_DIR/lib.sh"
source "$SCRIPT_DIR/lock-xray.sh"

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


ss_header() {
  clear
  local domain=$(get_domain)
  local count=$(count_ss)
  local xray_st xray_col
  systemctl is-active --quiet xray \
    && { xray_st="RUNNING"; xray_col="$PM_G"; } || { xray_st="STOPPED"; xray_col="$PM_R"; }

  pm_setw 54 0
  pm_top
  pm_center "${PM_B}SHADOWSOCKS WEBSOCKET${PM_N}"
  pm_mid
  pm_kv "Domain"      "$domain"
  pm_kv "Status Xray" "$xray_st" "$xray_col"
  pm_kv "WS TLS" "443 - /ss-ws"
  pm_kv "gRPC TLS" "443 - ss-grpc"
  pm_kv "Method" "aes-128-gcm"
  pm_kv "Total Akun"  "$count akun"
  pm_bot
}

ss_menu() {
  ss_header
  pm_setw 54 0
  pm_top
  pm_row2 01 'Buat Akun'        02 'Info Akun'
  pm_row2 03 'Detail Akun'      04 'Hapus Akun' "$PM_O" "$PM_R"
  pm_row2 05 'Perpanjang Akun'  06 'List Semua Akun'
  pm_row2 07 'Edit Limit & Kuota' 08 'Lock Akun'
  pm_row2 09 'Unlock Akun' 00 'Kembali' "$PM_O" "$PM_D"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih [0-9]${PM_N} : "
  read -r choice

  case "$choice" in
    1) do_create_ss ;;
    2) do_info_ss ;;
    3) do_detail_ss ;;
    4) do_delete_ss ;;
    5) do_renew_ss ;;
    6) do_list_ss ;;
    7) do_edit_limit_ss ;;
    8) do_lock_ss ;;
    9) do_unlock_ss ;;
    0) bash $SCRIPT_DIR/menu.sh ;;
    *) echo -e "  ${RED}[!] Pilihan tidak valid${NC}"; sleep 1; ss_menu ;;
  esac
}

do_create_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${WHITE}BUAT AKUN SHADOWSOCKS BARU${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username     ${NC}: "; read -r username
  [[ -z "$username" ]] && { echo -e "  ${RED}[!] Username kosong!${NC}"; sleep 2; ss_menu; return; }
  grep -q "^$username|" "$DB_SS" 2>/dev/null && { echo -e "  ${RED}[!] Username sudah ada!${NC}"; sleep 2; ss_menu; return; }
  echo -e "  ${WHITE}Tipe Akun${NC}: ${GREEN}[1]${NC} Reguler (hari)   ${YELLOW}[2]${NC} Trial (jam)"
  echo -ne "  ${WHITE}Pilih [1/2]${NC} [default: 1]: "
  read -r tipe; tipe="${tipe:-1}"

  local days=0 trial_hours=0
  if [[ "$tipe" == "2" ]]; then
    echo -ne "  ${YELLOW}Durasi trial (jam)${NC} [default: ${TRIAL_HOURS_DEFAULT:-1}]: "
    read -r trial_hours; trial_hours="${trial_hours:-${TRIAL_HOURS_DEFAULT:-1}}"
    [[ ! "$trial_hours" =~ ^[0-9]+$ ]] && trial_hours="${TRIAL_HOURS_DEFAULT:-1}"
  else
    echo -ne "  ${YELLOW}Masa aktif (hari)${NC}: "
    read -r days; days=${days:-30}
    [[ ! "$days" =~ ^[0-9]+$ ]] && { echo -e "  ${RED}[!] Harus angka!${NC}"; sleep 2; ss_menu; return; }
  fi

  echo -ne "  ${YELLOW}Limit Device/IP${NC} [default: ${IP_LIMIT_DEFAULT:-2}, 0=unlimited]: "
  read -r ip_limit; ip_limit="${ip_limit:-${IP_LIMIT_DEFAULT:-2}}"
  [[ ! "$ip_limit" =~ ^[0-9]+$ ]] && ip_limit="${IP_LIMIT_DEFAULT:-2}"

  echo -ne "  ${YELLOW}Limit Kuota (GB)${NC} [default: $(fmt_quota "$QUOTA_DEFAULT_MB"), 0=unlimited]: "
  read -r quota_gb
  local quota_mb
  if [[ -z "$quota_gb" ]]; then quota_mb="${QUOTA_DEFAULT_MB:-0}"
  elif [[ "$quota_gb" =~ ^[0-9]+$ ]]; then quota_mb=$(( quota_gb * 1024 ))
  else quota_mb="${QUOTA_DEFAULT_MB:-0}"; fi

  local pass=$(create_ss "$username" "$days" "$ip_limit" "$quota_mb" "$trial_hours")
  local domain=$(get_domain)
  local exp masa_label
  if [[ "$trial_hours" -gt 0 ]]; then
    exp=$(get_ss_info "$username" | cut -d'|' -f4)
    masa_label="Trial ${trial_hours} jam"
  else
    exp=$(get_exp_date "$days")
    masa_label="${days} hari"
  fi
  local link_ws=$(gen_ss_link "$username" "$pass" "$domain" "ws")
  local link_grpc=$(gen_ss_link "$username" "$pass" "$domain" "grpc")

  clear
  pm_top
  pm_line "${WHITE}         ✓  AKUN SHADOWSOCKS BERHASIL DIBUAT${NC}"
  pm_mid
  pm_line "${YELLOW}Username        ${NC}: ${WHITE}$username${NC}"
  pm_line "${YELLOW}Password        ${NC}: ${WHITE}$pass${NC}"
  pm_line "${YELLOW}Method          ${NC}: ${WHITE}aes-128-gcm${NC}"
  pm_line "${YELLOW}Domain          ${NC}: ${WHITE}$domain${NC}"
  pm_line "${YELLOW}Dibuat          ${NC}: ${WHITE}$(date +"%Y-%m-%d")${NC}"
  pm_line "${YELLOW}Expired         ${NC}: ${WHITE}$exp${NC} ($masa_label)"
  pm_line "${YELLOW}Limit Device/IP ${NC}: ${WHITE}$(fmt_limit "$ip_limit")${NC}"
  pm_line "${YELLOW}Limit Kuota     ${NC}: ${WHITE}$(fmt_quota "$quota_mb")${NC}"
  pm_mid
  pm_line "${WHITE}WS TLS     ${NC}: Host ${WHITE}$domain${NC}  Port ${WHITE}443${NC}  Path ${WHITE}/ss-ws${NC}  TLS ${GREEN}ON${NC}"
  pm_line "${WHITE}gRPC TLS   ${NC}: Host ${WHITE}$domain${NC}  Port ${WHITE}443${NC}  Service ${WHITE}ss-grpc${NC}  TLS ${GREEN}ON${NC}"
  pm_bot
  echo -e "  ${WHITE}Link WS:${NC}"
  echo -e "  ${GREEN}$link_ws${NC}"
  echo -e "  ${WHITE}Link gRPC:${NC}"
  echo -e "  ${GREEN}$link_grpc${NC}"
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  ss_menu
}

do_info_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${WHITE}INFO AKUN SHADOWSOCKS${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username
  local info=$(get_ss_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; ss_menu; return; }

  local pass=$(echo "$info" | cut -d'|' -f2)
  local method=$(echo "$info" | cut -d'|' -f3)
  local exp=$(echo "$info"  | cut -d'|' -f4)
  local created=$(echo "$info" | cut -d'|' -f5)
  local ip_limit=$(echo "$info" | cut -d'|' -f6); ip_limit="${ip_limit:-${IP_LIMIT_DEFAULT:-2}}"
  local quota_mb=$(echo "$info" | cut -d'|' -f7); quota_mb="${quota_mb:-0}"
  local online=$(get_xray_user_online "$username")
  local used_mb=$(get_xray_user_traffic_mb "$username")
  local remaining=$(days_until_exp "$exp")
  local sc="${GREEN}"; local st="AKTIF"
  [[ $remaining -lt 0 ]] && { sc="${RED}";     st="EXPIRED"; }
  [[ $remaining -le 3 && $remaining -ge 0 ]] && { sc="${YELLOW}"; st="SEGERA EXPIRED"; }
  is_quota_disabled "ss" "$username" && { sc="${RED}"; st="SUSPENDED (kuota habis)"; }

  echo ""
  pm_top
  pm_line "${YELLOW}Username        ${NC}: ${WHITE}$username${NC}"
  pm_line "${YELLOW}Password        ${NC}: ${WHITE}$pass${NC}"
  pm_line "${YELLOW}Method          ${NC}: ${WHITE}$method${NC}"
  pm_line "${YELLOW}Dibuat          ${NC}: ${WHITE}$created${NC}"
  pm_line "${YELLOW}Expired         ${NC}: ${WHITE}$exp${NC}"
  pm_line "${YELLOW}Sisa            ${NC}: ${WHITE}$remaining hari${NC}"
  pm_line "${YELLOW}Status          ${NC}: ${sc}● $st${NC}"
  pm_line "${YELLOW}Device Aktif    ${NC}: ${WHITE}$online${NC} / ${WHITE}$(fmt_limit "$ip_limit")${NC}"
  pm_line "${YELLOW}Kuota Terpakai  ${NC}: ${WHITE}$(fmt_quota "$used_mb")${NC} / ${WHITE}$(fmt_quota "$quota_mb")${NC}"
  pm_bot
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  ss_menu
}

do_edit_limit_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${WHITE}EDIT LIMIT DEVICE/IP & KUOTA${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username
  local info=$(get_ss_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; ss_menu; return; }

  local cur_ip=$(echo "$info" | cut -d'|' -f6); cur_ip="${cur_ip:-${IP_LIMIT_DEFAULT:-2}}"
  local cur_quota=$(echo "$info" | cut -d'|' -f7); cur_quota="${cur_quota:-0}"

  echo -ne "  ${YELLOW}Limit Device/IP baru${NC} [saat ini: $(fmt_limit "$cur_ip")]: "
  read -r new_ip; new_ip="${new_ip:-$cur_ip}"; [[ ! "$new_ip" =~ ^[0-9]+$ ]] && new_ip="$cur_ip"

  echo -ne "  ${YELLOW}Limit Kuota baru (GB)${NC} [saat ini: $(fmt_quota "$cur_quota")]: "
  read -r new_gb
  local new_quota
  if [[ -z "$new_gb" ]]; then new_quota="$cur_quota"
  elif [[ "$new_gb" =~ ^[0-9]+$ ]]; then new_quota=$(( new_gb * 1024 ))
  else new_quota="$cur_quota"; fi

  edit_ss_limits "$username" "$new_ip" "$new_quota"
  echo -e "  ${GREEN}[✓] Limit '$username' diperbarui: device/IP=$(fmt_limit "$new_ip"), kuota=$(fmt_quota "$new_quota")${NC}"
  sleep 2
  ss_menu
}

do_detail_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${WHITE}DETAIL AKUN SHADOWSOCKS${NC}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username
  local info=$(get_ss_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; ss_menu; return; }

  local pass=$(echo "$info" | cut -d'|' -f2)
  local method=$(echo "$info" | cut -d'|' -f3)
  local exp=$(echo "$info"  | cut -d'|' -f4)
  local created=$(echo "$info" | cut -d'|' -f5)
  local domain=$(get_domain)
  local remaining=$(days_until_exp "$exp")
  local link_ws=$(gen_ss_link "$username" "$pass" "$domain" "ws")
  local link_grpc=$(gen_ss_link "$username" "$pass" "$domain" "grpc")

  clear
  pm_top
  pm_line "${WHITE}            ◈  DETAIL AKUN SHADOWSOCKS  ◈${NC}"
  pm_mid
  pm_line "${YELLOW}Username   ${NC}: ${WHITE}$username${NC}"
  pm_line "${YELLOW}Password   ${NC}: ${WHITE}$pass${NC}"
  pm_line "${YELLOW}Method     ${NC}: ${WHITE}$method${NC}"
  pm_line "${YELLOW}Dibuat     ${NC}: ${WHITE}$created${NC}"
  pm_line "${YELLOW}Expired    ${NC}: ${WHITE}$exp${NC}"
  pm_line "${YELLOW}Sisa       ${NC}: ${WHITE}$remaining hari${NC}"
  pm_mid
  pm_line "${WHITE}WS TLS     ${NC}: Host ${WHITE}$domain${NC}  Port ${WHITE}443${NC}  Path ${WHITE}/ss-ws${NC}  TLS ${GREEN}ON${NC}"
  pm_line "${WHITE}gRPC TLS   ${NC}: Host ${WHITE}$domain${NC}  Port ${WHITE}443${NC}  Service ${WHITE}ss-grpc${NC}  TLS ${GREEN}ON${NC}"
  pm_bot
  echo -e "  ${WHITE}Link WS:${NC}"
  echo -e "  ${GREEN}$link_ws${NC}"
  echo -e "  ${WHITE}Link gRPC:${NC}"
  echo -e "  ${GREEN}$link_grpc${NC}"
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  ss_menu
}

do_delete_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${RED}HAPUS AKUN SHADOWSOCKS${NC}"
  pm_bot
  echo ""
  do_list_ss_simple
  echo ""
  echo -ne "  ${YELLOW}Username yang dihapus${NC}: "; read -r username
  [[ -z "$(get_ss_info "$username")" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; ss_menu; return; }
  echo -ne "  ${RED}Konfirmasi hapus '$username'? [y/N]${NC}: "; read -r c
  [[ ! "$c" =~ ^[Yy]$ ]] && { echo -e "  ${YELLOW}Dibatalkan${NC}"; sleep 1; ss_menu; return; }
  delete_ss "$username"
  echo -e "  ${GREEN}[✓] Akun '$username' dihapus!${NC}"; sleep 2; ss_menu
}

do_renew_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${YELLOW}PERPANJANG AKUN SHADOWSOCKS${NC}"
  pm_bot
  echo ""
  do_list_ss_simple
  echo ""
  echo -ne "  ${YELLOW}Username${NC}: "; read -r username
  local info=$(get_ss_info "$username")
  [[ -z "$info" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; ss_menu; return; }
  local old_exp=$(echo "$info" | cut -d'|' -f4)
  echo -e "  ${YELLOW}Expired saat ini${NC}: ${WHITE}$old_exp${NC}"
  echo -ne "  ${YELLOW}Perpanjang (hari)${NC}: "; read -r days; days=${days:-30}
  renew_ss "$username" "$days"
  echo -e "  ${GREEN}[✓] Diperpanjang hingga ${WHITE}$(get_exp_date "$days")${NC}"; sleep 2; ss_menu
}

do_list_ss_simple() {
  local count=0
  pm_top
  pm_line "$(printf "  ${CYAN}%-22s %-12s %-8s${NC}\n" "USERNAME" "EXPIRED" "LIMIT")"
  pm_line "${DIM}PASSWORD (baris kedua tiap akun)${NC}"
  pm_mid
  while IFS='|' read -r user pass method exp created ip_limit quota_mb; do
    [[ -z "$user" ]] && continue
    local r=$(days_until_exp "$exp")
    local c="${WHITE}"
    [[ $r -lt 0 ]] && c="${RED}"
    [[ $r -le 3 && $r -ge 0 ]] && c="${YELLOW}"
    pm_line "$(printf "  ${c}%-22s %-12s %-8s${NC}\n" "$user" "$exp" "$(fmt_limit "$ip_limit")")"
    pm_line "${DIM}  ↳ $pass${NC}"
    ((count++))
  done < <(list_ss)
  pm_mid
  pm_line "${YELLOW}Total${NC}: ${WHITE}$count akun${NC}"
  pm_bot
}

do_list_ss() {
  clear
  pm_top
  pm_center "${WHITE}            ◈  DAFTAR AKUN SHADOWSOCKS  ◈${NC}"
  pm_bot
  echo ""
  do_list_ss_simple
  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  ss_menu
}

do_lock_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${YELLOW}LOCK AKUN SHADOWSOCKS${NC}"
  pm_bot
  echo ""
  do_list_ss_simple
  echo ""
  echo -ne "  ${YELLOW}Username yang di-lock${NC}: "; read -r username
  [[ -z "$(get_ss_info "$username")" ]] && { echo -e "  ${RED}[!] Akun tidak ditemukan!${NC}"; sleep 2; ss_menu; return; }
  echo -ne "  ${YELLOW}Konfirmasi lock '$username'? (tidak bisa connect sampai di-unlock) [y/N]${NC}: "; read -r c
  [[ ! "$c" =~ ^[Yy]$ ]] && { echo -e "  ${YELLOW}Dibatalkan${NC}"; sleep 1; ss_menu; return; }
  if xl_lock ss "$username"; then
    echo -e "  ${GREEN}[✓] Akun '$username' di-lock. Xray di-restart.${NC}"
  else
    echo -e "  ${RED}[!] Gagal lock: ${XL_MSG}${NC}"
  fi
  sleep 2; ss_menu
}

do_unlock_ss() {
  ss_header
  echo ""
  pm_top
  pm_center "${GREEN}UNLOCK AKUN SHADOWSOCKS${NC}"
  pm_bot
  echo ""
  local count=0 u at
  pm_top
  pm_line "$(printf "  ${CYAN}%-22s %-20s${NC}" "USERNAME" "DIKUNCI PADA")"
  pm_mid
  while IFS= read -r u; do
    [[ -z "$u" ]] && continue
    at=$(jq -r '.locked_at // "-"' "$(xl_file ss "$u")" 2>/dev/null)
    pm_line "$(printf "  ${YELLOW}%-22s %-20s${NC}" "$u" "$at")"
    ((count++))
  done < <(xl_list_locked ss)
  pm_mid
  pm_line "${YELLOW}Total${NC}: ${WHITE}$count akun terkunci${NC}"
  pm_bot
  if [[ "$count" -eq 0 ]]; then
    echo ""
    echo -e "  ${YELLOW}[!] Tidak ada akun SHADOWSOCKS yang terkunci${NC}"; sleep 2; ss_menu; return
  fi
  echo ""
  echo -ne "  ${YELLOW}Username yang di-unlock${NC}: "; read -r username
  [[ -z "$username" ]] && { echo -e "  ${RED}[!] Username kosong!${NC}"; sleep 2; ss_menu; return; }
  if xl_unlock ss "$username"; then
    echo -e "  ${GREEN}[✓] Akun '$username' di-unlock. Xray di-restart.${NC}"
  else
    echo -e "  ${RED}[!] Gagal unlock: ${XL_MSG}${NC}"
  fi
  sleep 2; ss_menu
}

ss_menu
