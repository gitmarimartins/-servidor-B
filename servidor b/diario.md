# Diário de desenvolvimento — Replicação MySQL 8.1 com Docker

## 1. Entendimento do problema

O problema solicitava a criação de um segundo servidor MySQL que funcionasse como backup automático do primeiro. A ideia adotada foi montar uma replicação source/replica, em que o servidor A recebe as operações principais e o servidor B replica automaticamente as alterações feitas em A.

A solução foi desenvolvida com Docker Compose para facilitar a criação de dois servidores separados dentro do GitHub Codespaces.

---

## 2. Criação da estrutura inicial

Primeiro, criei uma pasta para organizar os arquivos da solução:

```bash
mkdir mysql-replicacao-codespace
cd mysql-replicacao-codespace
mkdir -p mysql-a/init scripts
```

Depois, criei o arquivo `docker-compose.yml`, contendo dois serviços:

- `mysql-a`, representando o servidor principal;
- `mysql-b`, representando o servidor réplica.

O servidor A recebeu `server-id=1` e `log-bin=mysql-bin`, pois a replicação do MySQL depende do binary log para registrar as alterações. O servidor B recebeu `server-id=2`, além de `read-only` e `super-read-only`, para funcionar como cópia de segurança e evitar alterações manuais nele.

---

## 3. Primeira tentativa: subir os containers

Executei o comando:

```bash
docker compose up -d
```

Em seguida, conferi se os containers estavam rodando:

```bash
docker compose ps
```

Também testei conexão no servidor A:

```bash
docker exec -it mysql-a mysql -uroot -proot123
```

E no servidor B:

```bash
docker exec -it mysql-b mysql -uroot -proot123
```

---

## 4. Erro encontrado: tentativa de usar tag genérica

Inicialmente pensei em usar a imagem `mysql:8`, mas percebi que essa tag não garante especificamente a versão 8.1, pois tags genéricas podem apontar para versões mais novas da mesma família.

A correção foi fixar a imagem no arquivo `docker-compose.yml` como:

```yaml
image: mysql:8.1.0
```

Dessa forma, o ambiente fica mais fiel ao requisito da atividade, que pede MySQL 8.1.

---

## 5. Criação do usuário de replicação

No servidor A, foi necessário criar um usuário específico para a replicação:

```sql
CREATE USER IF NOT EXISTS 'replicador'@'%' IDENTIFIED BY 'replica123';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO 'replicador'@'%';
FLUSH PRIVILEGES;
```

Esses comandos foram colocados no arquivo:

```text
mysql-a/init/01-create-replication-user.sql
```

Assim, quando o container `mysql-a` é inicializado pela primeira vez, o usuário de replicação é criado automaticamente.

---

## 6. Erro encontrado: réplica sem informação do binary log

Ao configurar a réplica, não bastava apenas informar que o B deveria se conectar ao A. Era necessário descobrir em qual arquivo e posição do binary log o B deveria começar a leitura.

Para isso, executei no servidor A:

```bash
docker exec mysql-a mysql -uroot -proot123 -e "SHOW MASTER STATUS;"
```

Esse comando retorna informações semelhantes a:

```text
File              Position
mysql-bin.000003  157
```

Esses valores foram usados no comando `CHANGE REPLICATION SOURCE TO` executado no servidor B.

---

## 7. Erro encontrado: autenticação do usuário de replicação

Durante a configuração da réplica, a conexão poderia falhar por causa do plugin de autenticação padrão do MySQL 8, o `caching_sha2_password`.

Para evitar esse problema em ambiente de laboratório sem SSL, foi acrescentada a opção:

```sql
GET_SOURCE_PUBLIC_KEY=1
```

Assim, o comando de configuração da réplica ficou:

```sql
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='mysql-a',
  SOURCE_PORT=3306,
  SOURCE_USER='replicador',
  SOURCE_PASSWORD='replica123',
  SOURCE_LOG_FILE='mysql-bin.000003',
  SOURCE_LOG_POS=157,
  GET_SOURCE_PUBLIC_KEY=1;
```

Na prática, o nome do arquivo e a posição são capturados automaticamente pelo script `scripts/setup-replication.sh`.

---

## 8. Configuração final da replicação

Depois de obter o arquivo e a posição do binary log no servidor A, configurei o servidor B como réplica:

```bash
./scripts/setup-replication.sh
```

O script executa, de forma automática, os seguintes passos:

```bash
docker compose up -d
```

Depois aguarda o MySQL iniciar nos dois containers:

```bash
docker exec mysql-a mysqladmin ping -uroot -proot123 --silent
docker exec mysql-b mysqladmin ping -uroot -proot123 --silent
```

Em seguida, obtém a posição do binary log:

```bash
docker exec mysql-a mysql -uroot -proot123 -N -e "SHOW MASTER STATUS;"
```

Por fim, executa no servidor B:

```sql
STOP REPLICA;
RESET REPLICA ALL;
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='mysql-a',
  SOURCE_PORT=3306,
  SOURCE_USER='replicador',
  SOURCE_PASSWORD='replica123',
  SOURCE_LOG_FILE='arquivo_obtido_do_A',
  SOURCE_LOG_POS=posicao_obtida_do_A,
  GET_SOURCE_PUBLIC_KEY=1;
START REPLICA;
```

---

## 9. Verificação da replicação

Para testar, executei alterações no servidor A:

```bash
docker exec mysql-a mysql -uroot -proot123 -e "
CREATE DATABASE IF NOT EXISTS empresa;
CREATE TABLE IF NOT EXISTS empresa.eventos (
  id INT AUTO_INCREMENT PRIMARY KEY,
  descricao VARCHAR(255) NOT NULL,
  criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO empresa.eventos (descricao) VALUES ('registro criado no servidor A');
UPDATE empresa.eventos SET descricao = 'registro atualizado no servidor A' WHERE id = 1;
SELECT * FROM empresa.eventos;
"
```

Depois consultei o servidor B:

```bash
docker exec mysql-b mysql -uroot -proot123 -e "SELECT * FROM empresa.eventos;"
```

O resultado apareceu também no servidor B, comprovando que a alteração feita no servidor A foi refletida automaticamente na réplica.

---

## 10. Comando para conferir o status da réplica

Também conferi o status da replicação com:

```bash
docker exec mysql-b mysql -uroot -proot123 -e "SHOW REPLICA STATUS\\G"
```

Os campos mais importantes observados foram:

```text
Replica_IO_Running: Yes
Replica_SQL_Running: Yes
Seconds_Behind_Source: 0
Last_IO_Error:
Last_SQL_Error:
```

Isso indica que a thread de leitura e a thread de aplicação da réplica estavam funcionando corretamente.

---

## 11. Arquivo de evidência

Para facilitar a entrega da atividade, criei o arquivo:

```text
comandos-evidencia.sh
```

Esse arquivo executa comandos no servidor A, aguarda alguns segundos e depois consulta o servidor B para provar que os dados foram replicados.

O comando usado para rodar a evidência foi:

```bash
./comandos-evidencia.sh
```

---

## 12. Conclusão

A solução atendeu ao requisito proposto, pois foram criados dois servidores MySQL 8.1 em containers separados. O servidor A funciona como servidor principal e o servidor B como réplica automática. As alterações realizadas no servidor A são registradas no binary log e aplicadas no servidor B, garantindo uma cópia atualizada dos dados.
