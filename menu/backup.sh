#!/bin/bash
# ────────────────────────────────────────────────────────
#   menu/backup.sh -- Backup & Restore via Bot Telegram
#   (engine: addon/tg-backup.py)
#
#   CLI:  backup.sh install   pasang service+cron (non-interaktif, dipakai installer)
#         backup.sh now       backup sekarang & kirim ke Telegram
#         backup.sh           menu interaktif
#   Token & Chat ID dipakai bersama menu "Bot Telegram" (.pro-config).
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


PY="$SCRIPT_DIR/addon/tg-backup.py"
SVC="tg-backup-bot"
SVC_FILE="/etc/systemd/system/${SVC}.service"
CRON_FILE="/etc/cron.d/tg-backup"

has_token() { load_pro_config; [[ -n "$TELEGRAM_BOT_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]]; }

ensure_deps() {
  command -v python3 >/dev/null 2>&1 && command -v curl >/dev/null 2>&1 && return 0
  apt-get install -y python3 curl >/dev/null 2>&1
}

write_service() {
  cat > "$SVC_FILE" <<UNIT
[Unit]
Description=Telegram Backup/Restore Bot
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/bin/python3 -u $PY bot
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload 2>/dev/null
}

cron_on()  { echo "0 3 * * * root /usr/bin/python3 $PY backup >/dev/null 2>&1" > "$CRON_FILE"; }
cron_off() { rm -f "$CRON_FILE"; }
cron_is()  { [[ -f "$CRON_FILE" ]]; }
bot_is()   { systemctl is-active --quiet "$SVC" 2>/dev/null; }

bot_on() {
  has_token || { echo -e "  ${RED}[!] Bot Token/Chat ID belum diisi. Pilih menu 1 dulu.${NC}"; return 1; }
  ensure_deps
  [[ -f "$PY" ]] || { echo -e "  ${RED}[!] $PY tidak ada. Jalankan Update Script.${NC}"; return 1; }
  chmod +x "$PY"
  write_service
  systemctl enable --now "$SVC" >/dev/null 2>&1
  sleep 1
  if bot_is; then echo -e "  ${GREEN}[OK]${NC} Bot backup aktif. Buka bot di Telegram, kirim /start"
  else echo -e "  ${RED}[!] Bot gagal jalan.${NC} Cek: journalctl -u $SVC -n 20"; return 1; fi
}

bot_off() {
  systemctl disable --now "$SVC" >/dev/null 2>&1
  echo -e "  ${GREEN}[OK]${NC} Bot backup dimatikan."
}

# Dipakai installer: pasang service + cron harian; bot hanya dijalankan kalau token sudah ada
do_install() {
  ensure_deps
  [[ -f "$PY" ]] || { echo "  [!] $PY tidak ada, backup dilewati"; return 0; }
  chmod +x "$PY"
  write_service
  cron_on
  if has_token; then
    systemctl enable --now "$SVC" >/dev/null 2>&1
    sleep 1
    if bot_is; then echo -e "  ${GREEN}[OK]${NC} Bot backup/restore Telegram aktif (backup otomatis tiap 03:00)"
    else echo -e "  ${YELLOW}[!]${NC} Bot backup belum jalan, cek: journalctl -u $SVC -n 20"; fi
  else
    echo -e "  ${YELLOW}[INFO]${NC} Token Telegram belum diisi: isi lewat menu 'Backup & Restore' -> 1, lalu bot aktif otomatis."
  fi
}

setup_token() {
  load_pro_config
  echo ""
  echo -e "  ${DIM}1. Chat @BotFather -> /newbot -> dapat TOKEN${NC}"
  echo -e "  ${DIM}2. Chat @userinfobot -> catat 'Id' kamu -> CHAT ID${NC}"
  echo ""
  echo -ne "  ${YELLOW}Bot Token${NC} [Enter = biarkan '${TELEGRAM_BOT_TOKEN:+tersimpan}${TELEGRAM_BOT_TOKEN:-kosong}']: "
  read -r t; t="${t:-$TELEGRAM_BOT_TOKEN}"
  echo -ne "  ${YELLOW}Chat ID${NC}   [Enter = biarkan '${TELEGRAM_CHAT_ID:-kosong}']: "
  read -r c; c="${c:-$TELEGRAM_CHAT_ID}"
  TELEGRAM_BOT_TOKEN="$t"; TELEGRAM_CHAT_ID="$c"
  save_pro_config
  if has_token; then
    cron_on
    # restart supaya token baru terbaca
    write_service; ensure_deps; systemctl enable "$SVC" >/dev/null 2>&1; systemctl restart "$SVC" >/dev/null 2>&1
    sleep 1
    bot_is && echo -e "  ${GREEN}[OK]${NC} Tersimpan. Bot backup aktif, kirim /start di Telegram." \
           || echo -e "  ${RED}[!] Tersimpan, tapi bot belum jalan.${NC} Cek: journalctl -u $SVC -n 20"
  else
    echo -e "  ${YELLOW}[!] Token/Chat ID kosong, bot tidak aktif.${NC}"
  fi
}

backup_now() {
  has_token || { echo -e "  ${RED}[!] Bot Token/Chat ID belum diisi (menu 1).${NC}"; return 1; }
  ensure_deps
  echo -e "  ${CYAN}[*]${NC} Membuat backup & mengirim ke Telegram..."
  python3 "$PY" backup && echo -e "  ${GREEN}[OK]${NC} Cek Telegram kamu." || echo -e "  ${RED}[!] Gagal.${NC}"
}

bk_menu() {
  clear
  load_pro_config
  local tk bs cs
  has_token && tk="${GREEN}terisi${NC}" || tk="${RED}belum diisi${NC}"
  bot_is && bs="${GREEN}AKTIF${NC}" || bs="${RED}mati${NC}"
  cron_is && cs="${GREEN}aktif (tiap 03:00)${NC}" || cs="${YELLOW}mati${NC}"
  pm_top
  pm_center "${WHITE}${BOLD}BACKUP & RESTORE (Bot Telegram)${NC}"
  pm_mid
  pm_line "Token/Chat ID  : $tk"
  pm_line "Bot perintah   : $bs"
  pm_line "Backup harian  : $cs"
  pm_mid
  pm_line "${WHITE}1)${NC} Isi / ubah Bot Token & Chat ID"
  pm_line "${WHITE}2)${NC} Backup sekarang (kirim ke Telegram)"
  pm_line "${WHITE}3)${NC} Aktifkan bot backup/restore"
  pm_line "${WHITE}4)${NC} Matikan bot"
  pm_line "${WHITE}5)${NC} Backup harian otomatis: nyala/mati"
  pm_line "${WHITE}0)${NC} Kembali"
  pm_bot
  echo -e "  ${DIM}Restore: kirim /restore ke bot, lalu kirim file backup (.tar.gz).${NC}"
  echo -ne "  ${PM_G}${PM_B}[?] Pilih${PM_N} : "
  read -r ch
  case "$ch" in
    1) setup_token ;;
    2) backup_now ;;
    3) bot_on ;;
    4) bot_off ;;
    5) if cron_is; then cron_off; echo -e "  ${GREEN}[OK]${NC} Backup harian dimatikan."; else cron_on; echo -e "  ${GREEN}[OK]${NC} Backup harian aktif (03:00)."; fi ;;
    0) exec bash "$SCRIPT_DIR/menu.sh" ;;
    *) echo -e "  ${RED}[!] Pilihan tidak valid${NC}" ;;
  esac
  echo -ne "  ${DIM}Tekan Enter...${NC}"; read -r
  bk_menu
}

case "${1:-}" in
  install) do_install ;;
  now)     backup_now ;;
  "")      bk_menu ;;
  *)       echo "Pakai: backup.sh [install|now]"; exit 1 ;;
esac
