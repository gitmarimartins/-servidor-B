#!/usr/bin/env bash
set -euo pipefail

ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-root123}"

echo "Criando banco, tabela, INSERT e UPDATE no servidor A..."
docker exec mysql-a mysql -uroot -p"$ROOT_PASSWORD" -e "
CREATE DATABASE IF NOT EXISTS empresa;
CREATE TABLE IF NOT EXISTS empresa.eventos (
  id INT AUTO_INCREMENT PRIMARY KEY,
  descricao VARCHAR(255) NOT NULL,
  criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO empresa.eventos (descricao) VALUES (CONCAT('registro criado no servidor A em ', NOW()));
SET @ultimo_id = LAST_INSERT_ID();
UPDATE empresa.eventos
SET descricao = CONCAT(descricao, ' | atualizado também no servidor A')
WHERE id = @ultimo_id;
SELECT 'SERVIDOR A' AS servidor, id, descricao, criado_em
FROM empresa.eventos
ORDER BY id DESC
LIMIT 5;
"

echo "Aguardando a réplica aplicar os eventos..."
sleep 3

echo "Consultando os mesmos dados no servidor B:"
docker exec mysql-b mysql -uroot -p"$ROOT_PASSWORD" -e "
SELECT 'SERVIDOR B' AS servidor, id, descricao, criado_em
FROM empresa.eventos
ORDER BY id DESC
LIMIT 5;
"

echo "Status resumido da replicação no servidor B:"
docker exec mysql-b mysql -uroot -p"$ROOT_PASSWORD" -e "SHOW REPLICA STATUS\\G" \
  | egrep "Replica_IO_Running|Replica_SQL_Running|Seconds_Behind_Source|Last_IO_Error|Last_SQL_Error" || true
