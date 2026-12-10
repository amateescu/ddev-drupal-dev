#ddev-generated
# The image for the testdb container in docker-compose.drupal-dev-testdb.yaml.
# It is the project's database image plus a data directory that is ready to
# use, in /opt/testdb-seed. On every start, that directory is copied into
# testdb's empty tmpfs data directory.
#
# DDEV's entrypoint sets up an empty data directory on start. It unpacks a
# backup of a starter database and runs the backup tool's --prepare step on
# it, which replays the backup's redo log. For MySQL that step takes about 4
# seconds. The result is the same every time, so here it runs once, when the
# image is built. A testdb start then takes about 1 second.
#
# The steps are copied from DDEV's /docker-entrypoint.sh. That script skips its
# own setup when the data directory has a db_mariadb_version.txt file. The
# version in the file must match the one computed from `mysqld -V` in the
# script. Otherwise the script runs mysql_upgrade before it starts the server.
#
# PostgreSQL images don't have /mysqlbase, so they are left unchanged.
ARG BASE_IMAGE
FROM ${BASE_IMAGE}
RUN set -eu; \
    [ -d /mysqlbase ] || exit 0; \
    tool=mariabackup; stream=mbstream; \
    if command -v mariadb-backup >/dev/null; then tool=mariadb-backup; fi; \
    if command -v xtrabackup >/dev/null; then tool=xtrabackup; stream=xbstream; fi; \
    seed=""; \
    for candidate in /mysqlbase/custom/base_db.zst /mysqlbase/custom/base_db.gz \
        /mysqlbase/custom/base_db.mbstream /mysqlbase/custom/base_db.xbstream \
        /mysqlbase/base_db.zst /mysqlbase/base_db.gz \
        /mysqlbase/base_db.mbstream /mysqlbase/base_db.xbstream; do \
      if [ -f "$candidate" ]; then seed="$candidate"; break; fi; \
    done; \
    [ -n "$seed" ]; \
    mkdir -p /tmp/base_db; \
    cd /tmp/base_db; \
    case "$seed" in \
      *.zst) zstd -dc --quiet "$seed" | $stream -x ;; \
      *.gz) gunzip -c "$seed" | $stream -x ;; \
      *) $stream -x < "$seed" ;; \
    esac; \
    $tool --prepare --skip-innodb-use-native-aio --target-dir /tmp/base_db > /tmp/prepare.log 2>&1 || { cat /tmp/prepare.log; exit 1; }; \
    $tool --copy-back --skip-innodb-use-native-aio --datadir=/opt/testdb-seed --target-dir /tmp/base_db > /tmp/copy-back.log 2>&1 || { cat /tmp/copy-back.log; exit 1; }; \
    PATH="$PATH:/usr/sbin:/usr/local/bin:/usr/local/mysql/bin" mysqld -V 2>/dev/null | awk '{print $3}' \
      | awk -F- '{ sub( /\.[0-9]+(-.*)?$/, "", $1); server_type="mysql"; if ($2 ~ /^MariaDB/) { server_type="mariadb" }; print server_type "_" $1 }' \
      > /opt/testdb-seed/db_mariadb_version.txt; \
    grep -q _ /opt/testdb-seed/db_mariadb_version.txt; \
    cd /; \
    rm -rf /tmp/base_db /tmp/prepare.log /tmp/copy-back.log; \
    chmod -R a+rX /opt/testdb-seed
