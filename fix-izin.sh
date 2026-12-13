IZIN_URL="https://raw.githubusercontent.com/Edi-ID/izin/main/izin.txt"
CACHE_DIR="/tmp/izin_cache"
CACHE_FILE="$CACHE_DIR/iplist.txt"
IPSAVE_FILE="/usr/bin/ipsave"
USER_FILE="/usr/bin/user"
EXP_FILE="/usr/bin/e"
mkdir -p "$CACHE_DIR" /etc/xray
MYIP=$(curl -s --max-time 5 ipv4.icanhazip.com || curl -s --max-time 5 ifconfig.me)
[ -z "$MYIP" ] && { echo "❌ Gagal mengambil IP"; exit 1; }
echo "$MYIP" > "$IPSAVE_FILE"
if [ ! -f "$CACHE_FILE" ] || find "$CACHE_FILE" -mmin +10 | grep -q .; then
curl -s --max-time 8 "$IZIN_URL" -o "$CACHE_FILE"
fi
DATA=$(grep -w "$MYIP" "$CACHE_FILE")
if [ -z "$DATA" ]; then
echo "❌ IP TIDAK TERDAFTAR"
rm -f "$USER_FILE" "$EXP_FILE"
exit 1
fi
USERNAME=$(awk '{print $2}' <<< "$DATA")
EXPIRED=$(awk '{print $3}' <<< "$DATA")
echo "$USERNAME" > "$USER_FILE"
echo "$EXPIRED" > "$EXP_FILE"
clear
printf '%s\n' \
"━━━━━━━━━━━━━━━━━━━━━━" \
" IZIN SCRIPT AKTIF ✅" \
" USER   : $USERNAME" \
" EXP    : $EXPIRED" \
" IP     : $MYIP" \
"━━━━━━━━━━━━━━━━━━━━━━"
sleep 2
clear
