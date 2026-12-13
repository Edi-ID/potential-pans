#!/bin/bash
# ============================================================
#   SLOWDNS (dnstt) — menu [23]   tampilan gaya Potato
# ============================================================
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


# ═══ SLOWDNS (dnstt) ═══════════════════════════════════════════
# SlowDNS = tunnel SSH lewat DNS (dnstt-server). Jalan di UDP 5300, nameserver (NS) sendiri.
# Akun disimpan TERPISAH di $SDNS_DB (tidak masuk ssh.db / Xray).
SDNS_BIN="/usr/local/bin/dnstt-server"
SDNS_DIR="/etc/slowdns"
SDNS_CONF="$SDNS_DIR/slowdns.conf"
SDNS_UNIT="/etc/systemd/system/slowdns.service"
SDNS_PORT=5300
SDNS_DB="${SDNS_DB:-$SCRIPT_DIR/db/slowdns.db}"      # user|password|expired(YYYY-MM-DD)|dibuat
SDNS_SELF="$SCRIPT_DIR/menu/slowdns.sh"

sdns_installed() { [[ -x "$SDNS_BIN" && -f "$SDNS_UNIT" && -f "$SDNS_CONF" ]]; }
sdns_active()    { systemctl is-active --quiet slowdns 2>/dev/null; }
sdns_cfg()       { [[ -f "$SDNS_CONF" ]] && grep -m1 "^$1=" "$SDNS_CONF" | cut -d= -f2-; }
sdns_pause()     { echo ""; read -rp "  Tekan Enter untuk kembali..." _; }
sdns_need_root() { [[ $EUID -eq 0 ]] || { echo -e "  ${PM_R}[!] Jalankan sebagai root${PM_N}"; return 1; }; }

sdns_msg() {   # judul warna teks...  -> box info/sukses/gagal
  local t="$1" col="$2"; shift 2
  pm_setw 54 0; pm_top; pm_center "${PM_B}${t}${PM_N}"; pm_mid
  local l; for l in "$@"; do pm_line " ${col}${l}${PM_N}"; done
  pm_bot
}

sdns_need_install() {   # return 0 kalau sudah terinstall, kalau belum tawarkan install
  sdns_installed && return 0
  sdns_msg "SLOWDNS BELUM TERINSTALL" "$PM_Y" "Install dulu lewat menu [01] Install SlowDNS" \
    "atau jalankan: bash $SDNS_SELF install"
  echo ""; read -rp "  Install sekarang? [y/N] : " a
  [[ "$a" =~ ^[Yy]$ ]] && sdns_install
  sdns_installed
}

sdns_detect_upstream() {   # port SSH yang sedang listen (OpenSSH 22 / Dropbear)
  local p
  for p in 22 442 109 143; do ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$p$" && { echo "$p"; return; }; done
  echo 22
}

sdns_build_dnstt() {   # go install dnstt-server (modul resmi), fallback Go terbaru bila Go bawaan terlalu lama
  export GOBIN=/usr/local/bin GOFLAGS=-buildvcs=false HOME="${HOME:-/root}"
  local goexe; goexe=$(command -v go || true)
  if [[ -n "$goexe" ]] && "$goexe" install www.bamsoftware.com/git/dnstt.git/dnstt-server@latest 2>/tmp/sdns-build.log; then return 0; fi
  echo -e "  ${PM_Y}[*] Go bawaan sistem tidak cukup / gagal build, mencoba Go resmi...${PM_N}"
  local ver="${GO_VER:-1.22.5}" arch; case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64) arch=arm64 ;; *) echo "arsitektur tidak didukung"; return 1 ;; esac
  rm -rf /usr/local/go-sdns && mkdir -p /usr/local/go-sdns \
    && curl -fsSL "https://go.dev/dl/go${ver}.linux-${arch}.tar.gz" | tar -xz -C /usr/local/go-sdns --strip-components=1 || return 1
  /usr/local/go-sdns/bin/go install www.bamsoftware.com/git/dnstt.git/dnstt-server@latest 2>>/tmp/sdns-build.log
}

sdns_install() {
  sdns_need_root || return 1
  pm_setw 54 0; pm_head "INSTALL SLOWDNS"
  if sdns_installed; then
    sdns_msg "SUDAH TERINSTALL" "$PM_G" "SlowDNS sudah terpasang. NS: $(sdns_cfg NS_DOMAIN)" "Pakai menu Restart / Cek Akun."
    return 0
  fi
  local dom up redir ip
  ip=$(get_server_ip)
  echo -e "  ${PM_G}Masukkan domain NS (zona yang didelegasikan ke VPS ini),${PM_N}"
  echo -e "  ${PM_D}contoh: sdns.domainkamu.com${PM_N}"
  pm_prompt "[?] Domain NS"; read -r dom
  dom="${dom,,}"
  [[ "$dom" =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || { sdns_msg "GAGAL" "$PM_R" "Domain NS tidak valid: ${dom:-kosong}"; return 1; }
  up=$(sdns_detect_upstream)
  pm_prompt "[?] Port SSH tujuan [$up]"; read -r a; [[ "$a" =~ ^[0-9]+$ ]] && up="$a"
  pm_prompt "[?] Alihkan UDP 53 -> $SDNS_PORT (wajib agar bisa lewat DNS publik) [Y/n]"; read -r redir
  [[ "$redir" =~ ^[Nn]$ ]] && redir=0 || redir=1

  echo -e "\n  ${PM_G}[1/5] Memasang paket (git, golang, curl)...${PM_N}"
  DEBIAN_FRONTEND=noninteractive apt-get install -y git golang-go curl ca-certificates >/dev/null 2>&1
  echo -e "  ${PM_G}[2/5] Membangun dnstt-server (1-3 menit)...${PM_N}"
  if ! sdns_build_dnstt || [[ ! -x "$SDNS_BIN" ]]; then
    sdns_msg "GAGAL BUILD" "$PM_R" "dnstt-server gagal dibangun. Log: /tmp/sdns-build.log" "Pastikan VPS bisa akses proxy.golang.org / go.dev"
    return 1
  fi
  echo -e "  ${PM_G}[3/5] Membuat key...${PM_N}"
  mkdir -p "$SDNS_DIR" && chmod 700 "$SDNS_DIR"
  [[ -f "$SDNS_DIR/server.key" ]] || "$SDNS_BIN" -gen-key -privkey-file "$SDNS_DIR/server.key" -pubkey-file "$SDNS_DIR/server.pub" >/dev/null 2>&1
  [[ -s "$SDNS_DIR/server.pub" ]] || { sdns_msg "GAGAL" "$PM_R" "Gagal membuat key"; return 1; }
  chmod 600 "$SDNS_DIR/server.key"
  printf 'NS_DOMAIN=%s\nUPSTREAM=127.0.0.1:%s\nPORT=%s\nREDIRECT=%s\n' "$dom" "$up" "$SDNS_PORT" "$redir" > "$SDNS_CONF"

  echo -e "  ${PM_G}[4/5] Membuat service systemd...${PM_N}"
  local pre="" post=""
  if [[ "$redir" == "1" ]]; then
    pre="ExecStartPre=-/bin/sh -c 'iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $SDNS_PORT 2>/dev/null || iptables -t nat -A PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $SDNS_PORT'"
    post="ExecStopPost=-/bin/sh -c 'iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $SDNS_PORT 2>/dev/null'"
  fi
  cat > "$SDNS_UNIT" <<UNIT
[Unit]
Description=SlowDNS (dnstt-server) UDP $SDNS_PORT
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
$pre
ExecStart=$SDNS_BIN -udp :$SDNS_PORT -privkey-file $SDNS_DIR/server.key $dom 127.0.0.1:$up
$post
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
UNIT
  command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active" && { ufw allow ${SDNS_PORT}/udp >/dev/null 2>&1; ufw allow 53/udp >/dev/null 2>&1; }
  mkdir -p "$(dirname "$SDNS_DB")"; touch "$SDNS_DB"; chmod 600 "$SDNS_DB"
  printf '*/5 * * * * root /bin/bash %s clean >> /var/log/vpn-slowdns-clean.log 2>&1\n' "$SDNS_SELF" > /etc/cron.d/vpn-slowdns-clean
  chmod 644 /etc/cron.d/vpn-slowdns-clean
  echo -e "  ${PM_G}[5/5] Menjalankan service...${PM_N}"
  systemctl daemon-reload && systemctl enable --now slowdns >/dev/null 2>&1; sleep 2
  echo ""
  if sdns_active; then sdns_msg "SLOWDNS TERPASANG" "$PM_G" "Service slowdns RUNNING di UDP $SDNS_PORT"; else
    sdns_msg "SERVICE BELUM JALAN" "$PM_R" "Cek: journalctl -u slowdns -n 30 --no-pager"; fi
  sdns_dns_help "$dom" "$ip"
}

sdns_dns_help() {   # $1 = domain NS, $2 = IP
  local parent="${1#*.}" host="tns.${1#*.}"
  echo ""
  pm_setw 54 0; pm_top; pm_center "${PM_B}ATUR DNS (di panel domain Kakak)${PM_N}"; pm_mid
  pm_kv "A  record"  "$host -> $2"
  pm_kv "NS record"  "$1 -> $host"
  pm_mid
  pm_line " ${PM_D}Tunggu propagasi DNS 5-30 menit. NS harus mengarah ke${PM_N}"
  pm_line " ${PM_D}A record VPS ini (bukan di-proxy Cloudflare / awan oranye).${PM_N}"
  pm_bot
  echo ""
  echo -e "  ${PM_G}Public Key (salin untuk aplikasi):${PM_N}"
  echo "$(cat "$SDNS_DIR/server.pub" 2>/dev/null)"
}

sdns_status_box() {
  local on=0; sdns_active && on=1
  pm_setw 54 0; pm_top; pm_center "${PM_B}STATUS SLOWDNS${PM_N}"; pm_mid
  pm_line " $(pm_dots_st $on)   ${PM_D}port ${SDNS_PORT}/udp${PM_N}"
  pm_kv "NS Domain" "$(sdns_cfg NS_DOMAIN)"
  pm_kv "Tujuan SSH" "$(sdns_cfg UPSTREAM)"
  pm_kv "Akun" "$(grep -c . "$SDNS_DB" 2>/dev/null || echo 0)"
  pm_bot
}

sdns_user_taken() {
  getent passwd "$1" >/dev/null && return 0
  grep -qs "^$1|" "$SDNS_DB" && return 0
  grep -qs "^$1|" "$SCRIPT_DIR"/db/*.db 2>/dev/null && return 0
  return 1
}

sdns_create() {
  sdns_need_root || return 1
  sdns_need_install || return 1
  pm_setw 54 0; pm_head "BUAT AKUN SLOWDNS"
  local u p d exp today ip
  pm_prompt "[?] Username (huruf kecil/angka, 3-20)"; read -r u
  [[ "$u" =~ ^[a-z][a-z0-9_]{2,19}$ ]] || { sdns_msg "GAGAL" "$PM_R" "Username tidak valid"; return 1; }
  sdns_user_taken "$u" && { sdns_msg "GAGAL" "$PM_R" "Username sudah dipakai"; return 1; }
  pm_prompt "[?] Password (kosong = acak)"; read -r p
  [[ -z "$p" ]] && p=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 10)
  [[ "$p" =~ ^[A-Za-z0-9._@#%+=-]{3,40}$ ]] || { sdns_msg "GAGAL" "$PM_R" "Password hanya huruf/angka/._@#%+=- (3-40)"; return 1; }
  pm_prompt "[?] Masa aktif (hari) [7]"; read -r d; d="${d:-7}"
  [[ "$d" =~ ^[0-9]{1,4}$ && "$d" -ge 1 ]] || { sdns_msg "GAGAL" "$PM_R" "Jumlah hari tidak valid"; return 1; }
  exp=$(date -d "+${d} days" +%F); today=$(date +%F)
  grep -qx /bin/false /etc/shells || echo /bin/false >> /etc/shells
  useradd -M -s /bin/false -e "$exp" "$u" 2>/dev/null && echo "$u:$p" | chpasswd || { sdns_msg "GAGAL" "$PM_R" "Gagal membuat user sistem"; userdel -f "$u" 2>/dev/null; return 1; }
  printf '%s|%s|%s|%s\n' "$u" "$p" "$exp" "$today" >> "$SDNS_DB"
  ip=$(get_server_ip)
  echo ""
  pm_setw 54 0; pm_top; pm_center "${PM_B}AKUN SLOWDNS DIBUAT${PM_N}"; pm_mid
  pm_kv "Username" "$u"; pm_kv "Password" "$p"
  pm_kv "NS Domain" "$(sdns_cfg NS_DOMAIN)"; pm_kv "IP VPS" "$ip"
  pm_kv "Port" "${SDNS_PORT}/udp (DNS 53)"
  pm_kv "Dibuat" "$today"; pm_kv "Expired" "$exp"
  pm_bot
  echo ""
  echo -e "  ${PM_G}Public Key:${PM_N}"
  cat "$SDNS_DIR/server.pub"
  echo ""
}

sdns_kill_del() {   # $1=user : putus koneksi, hapus user sistem + home + baris db
  local u="$1"
  pkill -KILL -u "$u" 2>/dev/null; sleep 1; pkill -9 -u "$u" 2>/dev/null
  getent passwd "$u" >/dev/null && userdel -f "$u" 2>/dev/null
  [[ -n "$u" && -d "/home/$u" ]] && rm -rf -- "/home/$u"
  [[ -f "$SDNS_DB" ]] && sed -i "/^${u}|/d" "$SDNS_DB"
}

sdns_list_box() {   # tabel akun
  pm_setw 54 0; pm_top; pm_center "${PM_B}DAFTAR AKUN SLOWDNS${PM_N}"; pm_mid
  pm_line "$(printf " ${PM_G}${PM_B}%-16s %-11s %-6s %s${PM_N}" "USERNAME" "EXPIRED" "SISA" "STATUS")"
  pm_mid
  local u p e c n=0 today_s now_s left st
  today_s=$(date -d "$(date +%F)" +%s)
  if [[ -s "$SDNS_DB" ]]; then
    while IFS='|' read -r u p e c; do
      [[ -z "$u" ]] && continue
      n=$((n + 1))
      left=$(( ($(date -d "$e" +%s 2>/dev/null || echo 0) - today_s) / 86400 ))
      if (( left < 0 )); then st="${PM_R}EXPIRED${PM_N}"; else st="${PM_G}AKTIF${PM_N}"; fi
      getent passwd "$u" >/dev/null || st="${PM_R}HILANG${PM_N}"
      pm_line "$(printf " ${PM_G}%-16s${PM_N} ${PM_O}%-11s %-6s${PM_N} %b" "$u" "$e" "${left}hr" "$st")"
    done < "$SDNS_DB"
  fi
  (( n == 0 )) && pm_line " ${PM_D}(belum ada akun SlowDNS)${PM_N}"
  pm_mid; pm_kv "Total" "$n akun"; pm_bot
}

sdns_delete() {
  sdns_need_root || return 1
  sdns_need_install || return 1
  pm_setw 54 0; pm_head "HAPUS AKUN SLOWDNS"
  sdns_list_box
  echo ""
  pm_prompt "[?] Username yang dihapus (kosong = batal)"; read -r u
  [[ -z "$u" ]] && return 0
  grep -q "^${u}|" "$SDNS_DB" 2>/dev/null || { sdns_msg "GAGAL" "$PM_R" "Akun '$u' tidak ada di daftar SlowDNS" "(akun SSH/Xray tidak bisa dihapus dari sini)"; return 1; }
  read -rp "  Yakin hapus '$u'? [y/N] : " a
  [[ "$a" =~ ^[Yy]$ ]] || { echo "  Dibatalkan."; return 0; }
  sdns_kill_del "$u"
  getent passwd "$u" >/dev/null && sdns_msg "GAGAL" "$PM_R" "User sistem '$u' masih ada" || sdns_msg "SUKSES" "$PM_G" "Akun SlowDNS '$u' dihapus"
}

sdns_check() {
  sdns_need_install || return 1
  pm_setw 54 0; pm_head "CEK AKUN SLOWDNS"
  sdns_status_box
  sdns_list_box
  echo ""
  echo -e "  ${PM_G}Public Key:${PM_N}"
  cat "$SDNS_DIR/server.pub"
}

sdns_restart() {
  sdns_need_root || return 1
  sdns_need_install || return 1
  systemctl restart slowdns; sleep 2
  if sdns_active; then sdns_msg "RESTART SLOWDNS" "$PM_G" "Service slowdns RUNNING (UDP $SDNS_PORT)"
  else sdns_msg "RESTART SLOWDNS" "$PM_R" "Service gagal jalan. Cek: journalctl -u slowdns -n 30 --no-pager"; fi
}

sdns_clean() {   # untuk cron: hapus akun SlowDNS yang sudah expired / user sistemnya hilang
  [[ -s "$SDNS_DB" ]] || exit 0
  local today u p e c; today=$(date +%F)
  while IFS='|' read -r u p e c; do
    [[ -z "$u" ]] && continue
    if [[ "$e" < "$today" || "$e" == "$today" ]] || ! getent passwd "$u" >/dev/null; then
      sdns_kill_del "$u"; echo "[$(date '+%F %T %Z')] SlowDNS dihapus: $u (exp $e)"
    fi
  done < <(cat "$SDNS_DB")
}

slowdns_menu() {
  while true; do
    pm_setw 54 0; clear
    pm_top; pm_center "${PM_B}SLOWDNS${PM_N}"; pm_mid
    if sdns_installed; then pm_line " $(pm_dots_st "$(sdns_active && echo 1 || echo 0)")  ${PM_D}UDP ${SDNS_PORT} | NS $(sdns_cfg NS_DOMAIN)${PM_N}"
    else pm_line " ${PM_Y}○ BELUM TERINSTALL${PM_N}  ${PM_D}-> pilih [01] untuk install${PM_N}"; fi
    pm_mid
    pm_line "$(pm_num 01 'Install SlowDNS')"
    pm_line "$(pm_num 02 'Buat Akun SlowDNS')"
    pm_line "$(pm_num 03 'Hapus Akun SlowDNS')"
    pm_line "$(pm_num 04 'Cek Akun SlowDNS')"
    pm_line "$(pm_num 05 'Restart SlowDNS')"
    pm_mid
    pm_line "$(pm_num 00 'Kembali' "$PM_D")"
    pm_bot
    echo ""
    pm_prompt "[?] Pilih menu [0-5]"; read -r c
    case "$c" in
      1|01) sdns_install; sdns_pause ;;
      2|02) sdns_create; sdns_pause ;;
      3|03) sdns_delete; sdns_pause ;;
      4|04) sdns_check; sdns_pause ;;
      5|05) sdns_restart; sdns_pause ;;
      0|00) return 0 ;;
      *) echo -e "  ${PM_R}[!] Pilihan tidak valid!${PM_N}"; sleep 1 ;;
    esac
  done
}

case "${1:-menu}" in
  install) sdns_install ;;
  clean)   sdns_clean ;;
  menu)    slowdns_menu; exec bash "$SCRIPT_DIR/menu.sh" ;;
  *) echo "Pemakaian: $0 [menu|install|clean]"; exit 1 ;;
esac
