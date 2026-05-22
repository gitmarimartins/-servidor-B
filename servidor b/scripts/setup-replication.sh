#!/usr/bin/env bash
set -euo pipefail

ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-root123}"
REPL_USER="${REPL_USER:-replicador}"
REPL_PASSWORD="${REPL_PASSWORD:-replica123}"

wait_mysql() {
  local container="$1"
  echo "Aguardando ${container} ficar pronto..."
  until docker exec "$container" mysqladmin ping -uroot -p"$ROOT_PASSWORD" --silent >/dev/null 2>&1; do
    sleep 2
  done
}

echo "Subindo os dois servidores MySQL..."
docker compose up -d

wait_mysql mysql-a
wait_mysql mysql-b

echo "Garantindo usuário de replicação no servidor A..."
docker exec mysql-a mysql -uroot -p"$ROOT_PASSWORD" -e "
CREATE USER IF NOT EXISTS '$REPL_USER'@'%' IDENTIFIED BY '$REPL_PASSWORD';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO '$REPL_USER'@'%';
FLUSH PRIVILEGES;
"

echo "Obtendo arquivo e posição atual do binary log no servidor A..."
STATUS=$(docker exec mysql-a mysql -uroot -p"$ROOT_PASSWORD" -N -e "SHOW MASTER STATUS;")
LOG_FILE=$(echo "$STATUS" | awk '{print $1}')
LOG_POS=$(echo "$STATUS" | awk '{print $2}')

if [[ -z "${LOG_FILE:-}" || -z "${LOG_POS:-}" ]]; then
  echo "Erro: não foi possível obter SHOW MASTER STATUS. Verifique se log-bin está ativo no mysql-a."
  exit 1
fi

echo "Binary log do A: $LOG_FILE posição $LOG_POS"

echo "Configurando o servidor B como réplica do servidor A..."
docker exec mysql-b mysql -uroot -p"$ROOT_PASSWORD" -e "
SET GLOBAL super_read_only = OFF;
SET GLOBAL read_only = OFF;
STOP REPLICA;
RESET REPLICA ALL;
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='mysql-a',
  SOURCE_PORT=3306,
  SOURCE_USER='$REPL_USER',
  SOURCE_PASSWORD='$REPL_PASSWORD',
  SOURCE_LOG_FILE='$LOG_FILE',
  SOURCE_LOG_POS=$LOG_POS,
  GET_SOURCE_PUBLIC_KEY=1;
START REPLICA;
SET GLOBAL read_only = ON;
SET GLOBAL super_read_only = ON;
"

sleep 2

echo "Status resumido da replicação no servidor B:"
docker exec mysql-b mysql -uroot -p"$ROOT_PASSWORD" -e "SHOW REPLICA STATUS\\G" \
  | egrep "Replica_IO_Running|Replica_SQL_Running|Seconds_Behind_Source|Last_IO_Error|Last_SQL_Error" || true

echo "Configuração concluída. Agora rode: ./scripts/test-replication.sh"
