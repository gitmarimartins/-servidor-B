# Replicação MySQL 8.1 com Docker no GitHub Codespaces

Esta solução cria dois servidores MySQL 8.1.0 usando Docker Compose:

- `mysql-a`: servidor principal, também chamado de source;
- `mysql-b`: servidor réplica, usado como backup automático do servidor A.

Quando um `CREATE`, `INSERT`, `UPDATE` ou `DELETE` é executado no servidor A, a alteração é registrada no binary log do A e aplicada automaticamente no servidor B pela replicação do MySQL.

## Como rodar no Codespaces

1. Abra o repositório no GitHub.
2. Clique em **Code > Codespaces > Create codespace**.
3. No terminal do Codespaces, entre na pasta do projeto.
4. Rode:

```bash
chmod +x scripts/*.sh comandos-evidencia.sh
./scripts/setup-replication.sh
./scripts/test-replication.sh
```

Para rodar o arquivo de evidência pedido na atividade:

```bash
./comandos-evidencia.sh
```

## Comandos úteis

Ver containers:

```bash
docker compose ps
```

Acessar o servidor A:

```bash
docker exec -it mysql-a mysql -uroot -proot123
```

Acessar o servidor B:

```bash
docker exec -it mysql-b mysql -uroot -proot123
```

Ver status da replicação no B:

```bash
docker exec mysql-b mysql -uroot -proot123 -e "SHOW REPLICA STATUS\\G"
```

Parar e remover tudo, inclusive os volumes:

```bash
docker compose down -v
```
