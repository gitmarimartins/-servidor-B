#!/usr/bin/env bash
set -euo pipefail

# Arquivo solicitado para evidenciar o funcionamento da solução.
# Ele mostra que comandos executados no servidor A aparecem no servidor B.

ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-root123}"

echo "1) Subir ambiente e configurar replicação"
./scripts/setup-replication.sh

echo ""
echo "2) Executar alterações no servidor A"
docker exec mysql-a mysql -uroot -p"$ROOT_PASSWORD" -e "
CREATE DATABASE IF NOT EXISTS empresa;
CREATE TABLE IF NOT EXISTS empresa.produtos (
  id INT AUTO_INCREMENT PRIMARY KEY,
  nome VARCHAR(100) NOT NULL,
  preco DECIMAL(10,2) NOT NULL,
  atualizado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
INSERT INTO empresa.produtos (nome, preco) VALUES ('Mouse sem fio', 89.90);
INSERT INTO empresa.produtos (nome, preco) VALUES ('Teclado mecânico', 249.90);
UPDATE empresa.produtos SET preco = 79.90 WHERE nome = 'Mouse sem fio';
SELECT 'DADOS NO SERVIDOR A' AS origem, id, nome, preco, atualizado_em FROM empresa.produtos;
"

echo ""
echo "3) Aguardar a réplica"
sleep 3

echo ""
echo "4) Consultar no servidor B para provar que replicou"
docker exec mysql-b mysql -uroot -p"$ROOT_PASSWORD" -e "
SELECT 'DADOS NO SERVIDOR B' AS origem, id, nome, preco, atualizado_em FROM empresa.produtos;
"

echo ""
echo "5) Conferir status da replicação"
docker exec mysql-b mysql -uroot -p"$ROOT_PASSWORD" -e "SHOW REPLICA STATUS\\G" \
  | egrep "Source_Host|Replica_IO_Running|Replica_SQL_Running|Seconds_Behind_Source|Last_IO_Error|Last_SQL_Error" || true
