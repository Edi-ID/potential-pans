#!/bin/bash
# ────────────────────────────────────────────────────────
#   ID VPN SCRIPT - BOT TELEGRAM & LIMIT AKUN (MENU UTAMA)
#   Pengaturan notifikasi Telegram + default limit device/IP
#   + default limit kuota utk semua protokol (SSH-WS & Xray)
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


tg_header() {
  clear
  local bot_status="${DIM}belum diaktifkan${NC}"
  [[ -n "$TELEGRAM_BOT_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]] && bot_status="${GREEN}AKTIF${NC} ${DIM}($TELEGRAM_CHAT_ID)${NC}"

  pm_top
  pm_center "${WHITE}${BOLD}BOT TELEGRAM & LIMIT AKUN${NC}"
  pm_center "${DIM}${PURPLE}pro edition${NC}"
  pm_mid
  pm_kv "Bot Telegram" "$bot_status"
  pm_2col "Baru $([[ "${TG_NOTIFY_CREATE:-1}" == "1" ]] && echo "${GREEN}ON${NC}" || echo "${RED}OFF${NC}")" \
          "Hapus $([[ "${TG_NOTIFY_DELETE:-1}" == "1" ]] && echo "${GREEN}ON${NC}" || echo "${RED}OFF${NC}")"
  pm_line "Limit Habis $([[ "${TG_NOTIFY_LIMIT:-1}" == "1" ]] && echo "${GREEN}ON${NC}" || echo "${RED}OFF${NC}")"
  pm_mid
  pm_kv "Limit Sesi (SSH)"       "$(fmt_limit "$SESSION_LIMIT_DEFAULT")"
  pm_kv "Limit Device/IP (Xray)" "$(fmt_limit "$IP_LIMIT_DEFAULT")"
  pm_kv "Limit Kuota (semua)"    "$(fmt_quota "$QUOTA_DEFAULT_MB")"
  pm_kv "Durasi Trial"           "${TRIAL_HOURS_DEFAULT:-1} jam"
  pm_bot
}

tg_menu() {
  tg_header
  pm_top
  pm_2col "$(pm_num 01 'Setup Bot Token' "$GREEN")" "$(pm_num 02 'Test Kirim Notifikasi' "$GREEN")"
  pm_2col "$(pm_num 03 'Default maxlogin')" "$(pm_num 04 'Default Limit Kuota')"
  pm_2col "$(pm_num 05 'Default Durasi Trial')" "$(pm_num 06 'Toggle Notifikasi' "$PURPLE")"
  pm_mid
  pm_2col "$(pm_num 07 'Matikan Bot Telegram' "$RED")" "$(pm_num 00 'Kembali' "$DIM")"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih [0-7]${PM_N} : "
  read -r choice

  case "$choice" in
    1) do_setup_bot ;;
    2) do_test_notify ;;
    3) do_edit_limit_default ;;
    4) do_edit_quota_default ;;
    5) do_edit_trial_default ;;
    6) do_toggle_notify ;;
    7) do_disable_bot ;;
    0) bash "$SCRIPT_DIR/menu.sh" ;;
    *) echo -e "  ${RED}[!] Pilihan tidak valid${NC}"; sleep 1; tg_menu ;;
  esac
}

do_setup_bot() {
  tg_header
  echo ""
  pm_top
  pm_center "${PM_B}SETUP BOT TELEGRAM${PM_N}"
  pm_mid
  pm_line " ${PM_G}1. Chat @BotFather di Telegram -> /newbot -> ikuti instruksi -> dapat TOKEN${PM_N}"
  pm_line " ${PM_G}2. Chat @userinfobot -> catat 'Id' kamu -> itu CHAT ID${PM_N}"
  pm_bot
  echo ""
  echo -ne "  ${YELLOW}Bot Token${NC} [Enter = biarkan '${TELEGRAM_BOT_TOKEN:-kosong}']: "
  read -r bot_token
  bot_token="${bot_token:-$TELEGRAM_BOT_TOKEN}"
  echo -ne "  ${YELLOW}Chat ID${NC}  [Enter = biarkan '${TELEGRAM_CHAT_ID:-kosong}']: "
  read -r chat_id
  chat_id="${chat_id:-$TELEGRAM_CHAT_ID}"

  TELEGRAM_BOT_TOKEN="$bot_token"
  TELEGRAM_CHAT_ID="$chat_id"
  save_pro_config

  echo ""
  if [[ -n "$TELEGRAM_BOT_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]]; then
    echo -ne "  ${CYAN}[*]${NC} Test kirim notifikasi... "
    if tg_notify "✅ <b>Setup Berhasil</b>

Bot Telegram utk domain <code>$(get_domain)</code> sudah aktif."; then
      echo -e "${GREEN}terkirim, cek Telegram kamu.${NC}"
    else
      echo -e "${RED}GAGAL${NC} -- cek lagi Bot Token/Chat ID-nya, mungkin salah."
    fi
  else
    echo -e "  ${YELLOW}[!] Bot Telegram dimatikan (token/chat id kosong).${NC}"
  fi
  echo -ne "  ${DIM}Tekan Enter...${NC}"; read -r
  tg_menu
}

do_test_notify() {
  tg_header
  if [[ -z "$TELEGRAM_BOT_TOKEN" || -z "$TELEGRAM_CHAT_ID" ]]; then
    echo -e "  ${RED}[!] Bot Telegram belum di-setup!${NC}"; sleep 2; tg_menu; return
  fi
  echo -ne "  ${CYAN}[*]${NC} Mengirim test notifikasi... "
  if tg_notify "🔔 <b>Test Notifikasi</b>

Domain: <code>$(get_domain)</code>
Waktu: <code>$(date +"%Y-%m-%d %H:%M:%S")</code>"; then
    echo -e "${GREEN}terkirim!${NC}"
  else
    echo -e "${RED}gagal terkirim.${NC}"
  fi
  echo -ne "  ${DIM}Tekan Enter...${NC}"; read -r
  tg_menu
}

do_edit_limit_default() {
  tg_header
  echo ""
  pm_top
  pm_center "${PM_B}DEFAULT LIMIT SESI & DEVICE/IP${PM_N}"
  pm_mid
  pm_line " ${PM_D}(0 = unlimited, dipakai kalau saat buat akun dikosongkan)${PM_N}"
  pm_bot
  echo -ne "  ${YELLOW}SSH / SSH-WS (Limit Sesi)${NC} [saat ini: ${SESSION_LIMIT_DEFAULT:-2}]: "
  read -r s; s="${s:-$SESSION_LIMIT_DEFAULT}"; [[ "$s" =~ ^[0-9]+$ ]] || s="$SESSION_LIMIT_DEFAULT"
  echo -ne "  ${YELLOW}Xray - VMess/VLess/Trojan/SS (Limit Device/IP)${NC} [saat ini: ${IP_LIMIT_DEFAULT:-2}]: "
  read -r x; x="${x:-$IP_LIMIT_DEFAULT}"; [[ "$x" =~ ^[0-9]+$ ]] || x="$IP_LIMIT_DEFAULT"

  SESSION_LIMIT_DEFAULT="$s"
  IP_LIMIT_DEFAULT="$x"
  save_pro_config
  echo -e "  ${GREEN}[✓] Default limit sesi (SSH) & limit device/IP (Xray) diperbarui.${NC}"; sleep 2; tg_menu
}

do_edit_quota_default() {
  tg_header
  echo ""
  pm_top
  pm_center "${PM_B}DEFAULT LIMIT KUOTA${PM_N}"
  pm_mid
  pm_line " ${PM_D}(berlaku semua protokol, 0 = unlimited)${PM_N}"
  pm_kv "Saat ini" "$(fmt_quota "$QUOTA_DEFAULT_MB")"
  pm_bot
  echo -ne "  ${YELLOW}Kuota baru dalam GB${NC} [0 = unlimited]: "
  read -r gb
  [[ "$gb" =~ ^[0-9]+$ ]] || { echo -e "  ${RED}[!] Harus angka!${NC}"; sleep 2; tg_menu; return; }
  QUOTA_DEFAULT_MB=$(( gb * 1024 ))
  save_pro_config
  echo -e "  ${GREEN}[✓] Default limit kuota diperbarui ke $(fmt_quota "$QUOTA_DEFAULT_MB").${NC}"; sleep 2; tg_menu
}

do_edit_trial_default() {
  tg_header
  echo ""
  pm_top
  pm_center "${PM_B}DEFAULT DURASI TRIAL${PM_N}"
  pm_mid
  pm_line " ${PM_D}(dalam jam, dipakai kalau saat buat akun dikosongkan)${PM_N}"
  pm_kv "Saat ini" "${TRIAL_HOURS_DEFAULT:-1} jam"
  pm_bot
  echo -ne "  ${YELLOW}Durasi trial baru (jam)${NC}: "
  read -r h
  [[ "$h" =~ ^[0-9]+$ ]] || { echo -e "  ${RED}[!] Harus angka!${NC}"; sleep 2; tg_menu; return; }
  [[ "$h" -eq 0 ]] && h=1
  TRIAL_HOURS_DEFAULT="$h"
  save_pro_config
  echo -e "  ${GREEN}[✓] Default durasi trial diperbarui ke ${h} jam.${NC}"; sleep 2; tg_menu
}

do_toggle_notify() {
  tg_header
  echo ""
  pm_top
  pm_center "${PM_B}TOGGLE NOTIFIKASI${PM_N}"
  pm_mid
  pm_line "$(pm_num 01 "Notif Akun Baru   : $([[ "${TG_NOTIFY_CREATE:-1}" == "1" ]] && echo ON || echo OFF)")"
  pm_line "$(pm_num 02 "Notif Akun Hapus  : $([[ "${TG_NOTIFY_DELETE:-1}" == "1" ]] && echo ON || echo OFF)")"
  pm_line "$(pm_num 03 "Notif Limit Habis : $([[ "${TG_NOTIFY_LIMIT:-1}" == "1" ]] && echo ON || echo OFF)")"
  pm_mid
  pm_line "$(pm_num 00 'Kembali' "$PM_D")"
  pm_bot
  echo ""
  echo -ne "  ${WHITE}Toggle mana [0-3]${NC}: "
  read -r c
  case "$c" in
    1) [[ "$TG_NOTIFY_CREATE" == "1" ]] && TG_NOTIFY_CREATE=0 || TG_NOTIFY_CREATE=1 ;;
    2) [[ "$TG_NOTIFY_DELETE" == "1" ]] && TG_NOTIFY_DELETE=0 || TG_NOTIFY_DELETE=1 ;;
    3) [[ "$TG_NOTIFY_LIMIT" == "1" ]] && TG_NOTIFY_LIMIT=0 || TG_NOTIFY_LIMIT=1 ;;
    0) tg_menu; return ;;
    *) echo -e "  ${RED}[!] Tidak valid${NC}"; sleep 1; do_toggle_notify; return ;;
  esac
  save_pro_config
  do_toggle_notify
}

do_disable_bot() {
  tg_header
  echo -ne "  ${RED}Yakin matikan Bot Telegram? [y/N]${NC}: "; read -r c
  [[ ! "$c" =~ ^[Yy]$ ]] && { echo -e "  ${YELLOW}Dibatalkan${NC}"; sleep 1; tg_menu; return; }
  TELEGRAM_BOT_TOKEN=""
  TELEGRAM_CHAT_ID=""
  save_pro_config
  echo -e "  ${GREEN}[✓] Bot Telegram dimatikan.${NC}"; sleep 2; tg_menu
}

tg_menu
