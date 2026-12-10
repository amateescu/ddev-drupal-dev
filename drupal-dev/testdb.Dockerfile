#ddev-generated
# The image for the testdb container in docker-compose.drupal-dev-testdb.yaml.
# It is the project's database image plus two things:
#
# - A data directory that is ready to use, in /opt/testdb-seed. On every start,
#   that directory is copied into testdb's empty tmpfs data directory.
# - /opt/testdb.cnf, which sets a small redo log. On every start, it is copied
#   to /etc/mysql/conf.d/zz-drupal-dev-testdb.cnf.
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
# DDEV sets a 256 MB redo log for the project database. On testdb the redo log
# is on tmpfs, so all of it stays in memory. 8 MB is the smallest size MySQL
# 8.0 accepts, and core's node kernel tests run just as fast with it. The
# option and the size depend on the server version:
#
# - MySQL 8.0 and later: innodb_redo_log_capacity. MySQL before 8.0.30
#   doesn't support it. Because of the loose- prefix, such a server logs a
#   warning and skips it instead of failing to start.
# - MySQL 5.6 and 5.7: innodb_log_file_size, for each of the 2 log files.
# - MariaDB 10.0 and later: innodb_log_file_size. MariaDB 10.0 to 10.4 have
#   2 log files, so they get 16 MB.
# - MySQL 5.5 and MariaDB 5.5: nothing. They can't resize the starter
#   database's two 48 MB redo log files and fail to start with another size.
#
# The copy sorts after the project's .ddev/mysql files in /etc/mysql/conf.d,
# so its values win over those and over DDEV's defaults. A project file with a
# name that sorts after it, such as zzz.cnf, still wins.
#
# The file isn't written to /etc/mysql/conf.d here. When the project has
# .ddev/mysql files, DDEV's entrypoint runs chmod on every file in that
# directory. The chmod fails on a file owned by root, and the entrypoint stops
# on the error. The copy made at start is owned by the user the container runs
# as.
#
# PostgreSQL images don't have /mysqlbase, so they are left unchanged.
#
# BASE_IMAGE is always set by the compose file. The default is only there
# because Docker warns about an ARG without one that is used in FROM.
ARG BASE_IMAGE="scratch"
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
    raw_version="$(PATH="$PATH:/usr/sbin:/usr/local/bin:/usr/local/mysql/bin" mysqld -V 2>/dev/null)"; \
    version="$(echo "$raw_version" | awk '{print $3}' \
      | awk -F- '{ sub( /\.[0-9]+(-.*)?$/, "", $1); server_type="mysql"; if ($2 ~ /^MariaDB/) { server_type="mariadb" }; print server_type "_" $1 }')"; \
    case "$version" in \
      mysql_[0-9]*.[0-9]*|mariadb_[0-9]*.[0-9]*) ;; \
      *) echo "Unexpected server version '$version' from: $raw_version"; exit 1 ;; \
    esac; \
    echo "$version" > /opt/testdb-seed/db_mariadb_version.txt; \
    case "$version" in \
      mysql_5.5|mariadb_5.5) redo="# The redo log keeps its size on this version." ;; \
      mysql_5.*) redo="innodb_log_file_size = 4M" ;; \
      mysql_*) redo="loose-innodb_redo_log_capacity = 8M" ;; \
      mariadb_*) redo="innodb_log_file_size = 8M" ;; \
    esac; \
    printf '# Written by drupal-dev/testdb.Dockerfile for %s.\n[mysqld]\n%s\n' "$version" "$redo" > /opt/testdb.cnf; \
    chmod 644 /opt/testdb.cnf; \
    cd /; \
    rm -rf /tmp/base_db /tmp/prepare.log /tmp/copy-back.log; \
    chmod -R a+rX /opt/testdb-seed
