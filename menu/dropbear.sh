#!/bin/bash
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


dropbear_menu() {
  clear
  local st port1 port2 port3
  systemctl is-active --quiet dropbear \
    && st="${GREEN}● RUNNING${NC}" || st="${RED}● STOPPED${NC}"

  port1=$(grep "DROPBEAR_PORT="    /etc/default/dropbear 2>/dev/null | cut -d= -f2)
  port2=$(grep "DROPBEAR_EXTRA"    /etc/default/dropbear 2>/dev/null | grep -oP '\-p \K[0-9]+' | head -1)
  port3=$(grep "DROPBEAR_EXTRA"    /etc/default/dropbear 2>/dev/null | grep -oP '\-p \K[0-9]+' | tail -1)
  port1=${port1:-442}; port2=${port2:-109}; port3=${port3:-143}

  pm_top
  pm_center "${WHITE}${BOLD}DROPBEAR SSH MANAGEMENT${NC}"
  pm_mid
  pm_kv "Status" "$st"
  pm_kv "Ports"  "$port1 / $port2 / $port3"
  pm_kv "Config" "/etc/default/dropbear"
  pm_mid
  pm_2col "$(pm_num 01 'Start' "$GREEN")"    "$(pm_num 02 'Stop' "$RED")"
  pm_2col "$(pm_num 03 'Restart')"           "$(pm_num 04 'Lihat Konfigurasi')"
  pm_2col "$(pm_num 05 'Lihat Log')"         "$(pm_num 06 'Ubah Port Utama')"
  pm_mid
  pm_line "$(pm_num 00 'Kembali ke Menu Utama' "$DIM")"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih [0-6]${PM_N} : "
  read -r choice

  case "$choice" in
    1)
      systemctl start dropbear 2>/dev/null \
        && echo -e "\n  ${GREEN}[✓] Dropbear berhasil distart${NC}" \
        || { service dropbear start 2>/dev/null; echo -e "\n  ${GREEN}[✓] Dropbear distart${NC}"; }
      sleep 2; dropbear_menu ;;
    2)
      systemctl stop dropbear 2>/dev/null \
        && echo -e "\n  ${YELLOW}[✓] Dropbear dihentikan${NC}" \
        || { service dropbear stop 2>/dev/null; echo -e "\n  ${YELLOW}[✓] Dropbear dihentikan${NC}"; }
      sleep 2; dropbear_menu ;;
    3)
      systemctl restart dropbear 2>/dev/null || service dropbear restart 2>/dev/null
      echo -e "\n  ${GREEN}[✓] Dropbear direstart${NC}"
      sleep 2; dropbear_menu ;;
    4)
      echo ""
      pm_top
      cat /etc/default/dropbear 2>/dev/null | sed 's/^/  /'
      pm_bot
      echo -ne "\n  ${DIM}Tekan Enter...${NC}"; read -r; dropbear_menu ;;
    5)
      echo ""
      pm_top
      journalctl -u dropbear -n 20 --no-pager 2>/dev/null | sed 's/^/  /' \
        || tail -20 /var/log/syslog 2>/dev/null | grep -i dropbear | sed 's/^/  /' \
        || echo -e "  ${YELLOW}Tidak ada log tersedia${NC}"
      pm_bot
      echo -ne "\n  ${DIM}Tekan Enter...${NC}"; read -r; dropbear_menu ;;
    6)
      echo ""
      echo -ne "  ${YELLOW}Port utama baru${NC}: "
      read -r newport
      if [[ "$newport" =~ ^[0-9]+$ && $newport -gt 0 && $newport -lt 65536 ]]; then
        sed -i "s/^DROPBEAR_PORT=.*/DROPBEAR_PORT=$newport/" /etc/default/dropbear
        systemctl restart dropbear 2>/dev/null || service dropbear restart 2>/dev/null
        echo -e "  ${GREEN}[✓] Port diubah ke ${WHITE}$newport${NC}"
      else
        echo -e "  ${RED}[!] Port tidak valid (1-65535)${NC}"
      fi
      sleep 2; dropbear_menu ;;
    0) bash $SCRIPT_DIR/menu.sh ;;
    *) echo -e "  ${RED}[!] Pilihan tidak valid${NC}"; sleep 1; dropbear_menu ;;
  esac
}

dropbear_menu
