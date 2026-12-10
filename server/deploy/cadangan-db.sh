#!/bin/sh
# Backup database Takar otomatis (dijalankan container `cadangan-db`, lihat docker-compose.yml).
#
# - Setiap CADANGAN_JAM (UTC) membuat takar-YYYYmmdd-HHMMSS.sql.gz di /cadangan
#   (di VPS: server/deploy/cadangan-db/).
# - Dump memakai --single-transaction: konsisten tanpa mengunci tabel, server tetap jalan.
# - Berkas lebih tua dari CADANGAN_SIMPAN_HARI hari dihapus.
# - Berkas ditulis dulu sebagai .tmp lalu di-rename, jadi berkas .sql.gz selalu utuh.
#
# Pulihkan (HATI-HATI: menimpa isi database):
#   gunzip -c cadangan-db/takar-....sql.gz | docker compose exec -T mysql \
#     sh -c 'mysql -u takar -p"$MYSQL_PASSWORD" takar'
set -eu

JAM="${CADANGAN_JAM:-19}"            # 19:00 UTC = 02:00 WIB
SIMPAN="${CADANGAN_SIMPAN_HARI:-14}"
TUJUAN=/cadangan

cadangkan() {
    nama="takar-$(date -u +%Y%m%d-%H%M%S).sql.gz"
    if mysqldump -h mysql -u takar --single-transaction --no-tablespaces \
        --set-gtid-purged=OFF takar | gzip -9 > "$TUJUAN/$nama.tmp"; then
        mv "$TUJUAN/$nama.tmp" "$TUJUAN/$nama"
        echo "$(date -u '+%F %T') cadangan dibuat: $nama ($(du -h "$TUJUAN/$nama" | cut -f1))"
    else
        rm -f "$TUJUAN/$nama.tmp"
        echo "$(date -u '+%F %T') GAGAL membuat cadangan" >&2
    fi
    find "$TUJUAN" -name 'takar-*.sql.gz' -mtime +"$SIMPAN" -delete
}

# Satu cadangan saat container mulai, supaya langsung ada salinan setelah deploy.
cadangkan
while true; do
    sekarang=$(date -u +%s)
    target=$(date -u -d "$(date -u +%F) $JAM:00:00" +%s)
    [ "$target" -le "$sekarang" ] && target=$((target + 86400))
    sleep $((target - sekarang))
    cadangkan
done
