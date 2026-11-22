#/bin/bash
# Генерирует TLS-сертификаты для доступа к приложению по HTTPS в локальной сети.
# PWA работает только в secure context, поэтому для доступа по IP/hostname
# нужен валидный сертификат (кроме localhost, который считается защищённым).
#
# Использование:
#   ./setup-https.sh                    # localhost + hostname + все IPv4 интерфейсов
#   ./setup-https.sh kitchen.local      # дополнительно указать свои имена/IP
#
# Результат кладётся в ./certs (в .gitignore):
#   fullchain.pem  - сертификат для nginx
#   privkey.pem    - приватный ключ для nginx
#   rootCA.pem     - корневой сертификат, его нужно установить на устройства

set -euo pipefail

CERT_DIR="certs"
DAYS=825 # максимальный срок для TLS-сертификата в большинстве браузеров

# --- Собираем список имён/IP для сертификата -------------------------------
HOSTS=(localhost 127.0.0.1 ::1)
HOSTS+=("$(hostname)" "$(hostname).local")
# Raspberry Pi часто доступен именно под этими именами по mDNS
HOSTS+=(raspberrypi raspberrypi.local)

# Все непустые IPv4-адреса глобальных интерфейсов (включая IP роутера для Pi)
if command -v ip >/dev/null 2>&1; then
  while read -r ip_addr; do
    [ -n "$ip_addr" ] && HOSTS+=("$ip_addr")
  done < <(ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1)
fi

# Пользовательские имена из аргументов скрипта
HOSTS+=("$@")

# Убираем дубликаты
mapfile -t HOSTS < <(printf '%s\n' "${HOSTS[@]}" | awk '!seen[$0]++')

mkdir -p "$CERT_DIR"
rm -f "$CERT_DIR"/fullchain.pem "$CERT_DIR"/privkey.pem

echo "Выдаю сертификат для:"
printf '  - %s\n' "${HOSTS[@]}"

if command -v mkcert >/dev/null 2>&1; then
  # mkcert сам создаёт локальный CA в $(mkcert -CAROOT), если его ещё нет.
  # -install добавляет CA в системное хранилище; если не вышло (нет certutil
  # или нет прав) - не страшно, сертификат всё равно будет выпущен, а CA
  # можно установить вручную из certs/rootCA.pem.
  mkcert -install >/dev/null 2>&1 \
    || echo "Внимание: не удалось добавить CA в системное хранилище этого ПК."

  mkcert -cert-file "$CERT_DIR/fullchain.pem" \
         -key-file "$CERT_DIR/privkey.pem" \
         "${HOSTS[@]}"

  cp "$(mkcert -CAROOT)/rootCA.pem" "$CERT_DIR/rootCA.pem"
else
  # Запасной вариант без mkcert: свой CA + листовой сертификат через openssl
  echo "mkcert не найден, использую openssl"

  if [ ! -f "$CERT_DIR/rootCA.pem" ]; then
    openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
      -keyout "$CERT_DIR/rootCA-key.pem" -out "$CERT_DIR/rootCA.pem" \
      -subj "/O=Reserves Local CA/CN=Reserves Local Root CA"
  fi

  openssl req -newkey rsa:2048 -nodes \
    -keyout "$CERT_DIR/privkey.pem" -out "$CERT_DIR/csr.pem" \
    -subj "/O=Reserves/CN=${HOSTS[0]}"

  # SAN обязателен: современные браузеры игнорируют CN
  {
    echo "subjectAltName=$(printf 'DNS:%s,IP:%s\n' "${HOSTS[@]}" | sed 's/DNS:\([^,]*\),IP::/IP:\1,/g; s/,$//')"
    echo "extendedKeyUsage=serverAuth"
    echo "keyUsage=digitalSignature,keyEncipherment"
  } > "$CERT_DIR/ext.cnf"

  openssl x509 -req -in "$CERT_DIR/csr.pem" \
    -CA "$CERT_DIR/rootCA.pem" -CAkey "$CERT_DIR/rootCA-key.pem" \
    -CAcreateserial -days "$DAYS" -sha256 \
    -extfile "$CERT_DIR/ext.cnf" -out "$CERT_DIR/fullchain.pem"

  rm -f "$CERT_DIR/csr.pem" "$CERT_DIR/ext.cnf" "$CERT_DIR/rootCA.srl"
fi

chmod 600 "$CERT_DIR/privkey.pem"

echo
echo "Готово. Файлы в $CERT_DIR/:"
ls -1 "$CERT_DIR"
echo
echo "Дальше:"
echo "  1. Пересоберите прод-контейнер: ./build.sh"
echo "  2. Откройте https://<IP-или-имя>:8443"
echo "  3. На каждом устройстве установите $CERT_DIR/rootCA.pem как доверенный"
echo "     корневой сертификат, иначе браузер будет показывать предупреждение."
