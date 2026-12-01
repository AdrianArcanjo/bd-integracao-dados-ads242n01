# Parte 1: Documentação do processo de importação

**Aluno:** Adrian Arcanjo Araujo (2377866)

## Ferramenta utilizada

- **SGBD:** PostgreSQL 16 (principal) e MySQL 8 / MariaDB (versão MySQL do DDL).
- **Importação:** script Python `scripts/importar.py` (pandas + openpyxl + psycopg2/pymysql), corrigido a partir do script do estagiário. O mesmo script importa no PostgreSQL (padrão) ou no MySQL (`SGBD=mysql`).
- **Conferência:** `SELECT COUNT(*)` em cada tabela, comparado com o número de linhas de cada aba. O próprio script faz isso no final.

Passo a passo (PostgreSQL):

```bash
createdb loja
psql -d loja -f sql/01_ddl_postgres.sql
pip install pandas openpyxl psycopg2-binary
export DB_PASSWORD=minha_senha          # PowerShell: $env:DB_PASSWORD="minha_senha"
python scripts/importar.py
```

MySQL: `mysql loja < sql/01_ddl_mysql.sql`, depois `pip install pymysql` e `SGBD=mysql DB_USER=root python scripts/importar.py`.

## Estrutura da planilha

Todas as abas têm cabeçalho na linha 1. O pandas lê as colunas de data já como data (`datetime`), não como número serial do Excel.

| Aba | Coluna | Tipo | Observação |
| --- | --- | --- | --- |
| venda (33 linhas) | venda_id | inteiro | 1 a 33 |
|  | data_emissao | data | jan a mar/2025 |
|  | horariomov | texto `HH:MM:SS` | sempre 08:00:00 |
|  | produto_id | texto | P1 a P28; P21 a P28 não existem no cadastro |
|  | qtde_vendida | decimal | 5 valores fracionados com unidade UN |
|  | valor_unitario | decimal (R$) | |
|  | filial_id | inteiro | 1, 2, 3; só a filial 1 existe no cadastro |
|  | item | inteiro | sempre 1 |
|  | unidade_medida | texto | sempre UN |
| pedido_compra (29 linhas) | pedido_id, item | inteiro | |
|  | data_pedido, data_entrega | data | |
|  | produto_id, descricao_produto | texto | |
|  | ordem_compra | inteiro | 0 em 11 pedidos (19 a 29) |
|  | qtde_pedida, qtde_entregue | decimal | |
|  | preco_compra | decimal (R$) | |
|  | filial_id, fornecedor_id | inteiro | fornecedor numérico (1, 2...) |
|  | (11 colunas sem cabeçalho, M a W) | misto | lixo colado nas linhas 22 a 30; ignorado |
|  | *(não existe qtde_pendente)* | | calculada: pedida − entregue |
| entradas_mercadoria (20 linhas) | data_entrada | data | |
|  | nro_nfe | texto | NFE1 a NFE20 |
|  | item, ordem_compra, filial_id | inteiro | |
|  | produto_id, descricao_produto | texto | |
|  | qtde_recebida, custo_unitario | decimal | |
| produtos_filial (20 linhas) | filial_id | inteiro | só filial 1 |
|  | **idproduto** | texto | no DDL a coluna é `produto_id` |
|  | descricao | texto | |
|  | estoque, preco_unitario, preco_compra, preco_venda | decimal | |
|  | idfornecedor | texto `F8` | formato diferente do pedido (8) |
| fornecedor (20 linhas) | idfornecedor | texto `F1` a `F20` | convertido para inteiro 1 a 20 |
|  | razao_social | texto | |

## Erros encontrados no DDL e como foram corrigidos

Ao rodar `sql/01_ddl_enunciado.sql` no PostgreSQL, venda e pedido_compra foram criadas, mas as outras três tabelas deram erro:

```
ERROR:  column "ordem_compra" named in key does not exist        (entradas_mercadoria)
ERROR:  syntax error at or near "("                              (produtos_filial)
ERROR:  column "idproduto" named in key does not exist           (fornecedor)
```

Corrigido um erro, o próximo aparece. A tabela abaixo lista todos, inclusive os que não geram erro de sintaxe, mas que são erros de modelagem:

| Tabela | Erro | Correção |
| --- | --- | --- |
| entradas_mercadoria | A PK usa `ordem_compra`, mas a coluna não foi declarada. É justamente o campo que liga a entrada ao pedido. | Coluna `ordem_compra int8 NOT NULL` criada. |
| produtos_filial | Falta a vírgula depois de `idfonecedor int4 NULL`, antes do `CONSTRAINT` (erro de sintaxe). | Vírgula incluída. |
| produtos_filial | A PK cita `idproduto`, que não existe (a coluna é `produto_id`). | PK `(filial_id, produto_id)`. |
| produtos_filial | Erros de digitação: `decricao` e `idfonecedor`. O script usa `descricao` e `idfornecedor`. | Renomeadas. |
| produtos_filial | `filial_id` declarado `NULL`, mas faz parte da PK. O MySQL recusa; o PostgreSQL força NOT NULL sem avisar. | `filial_id NOT NULL`. |
| produtos_filial | `produto_id varchar(255)`, mas nas outras tabelas é `varchar(25)`. | Padronizado em `varchar(25)`. |
| fornecedor | Erro de digitação: `idforncedor`. | `idfornecedor`. |
| fornecedor | A PK inclui `idproduto`, que não existe nessa tabela (e não faz sentido: o fornecedor não depende do produto). | PK só `(idfornecedor)`. |
| fornecedor / produtos_filial / pedido_compra | `idfornecedor` era `varchar` em fornecedor ("F1"), `int4` em produtos_filial (mas os dados vêm como "F8") e `int4` em pedido_compra (1, 2...). Assim não dá para relacionar. | Tudo `int4`; "F8" vira 8 na importação, e o código original fica em `fornecedor.codigo_origem`. FKs criadas. |
| pedido_compra / entradas_mercadoria | `pedido_id`, `item` e `ordem_compra` como `float8`: ponto flutuante em chave primária e em campo de ligação (comparação imprecisa). | `int8`/`int4`. |
| todas | Quantidades e valores em `float8` (erro de arredondamento em R$). | `numeric(14,3)` para quantidades e `numeric(12,4)` para valores. |
| venda | PK chamada `pk_consumo` (nome herdado de outra tabela). | Renomeada para `pk_venda` (só padronização). |
| MySQL | `public.`, casts `::character varying` e tipos `int8/float8` são sintaxe do PostgreSQL. | `sql/01_ddl_mysql.sql` sem schema, sem casts, com BIGINT/INT/DECIMAL e InnoDB. |

## Erros encontrados no script de importação e como foram corrigidos

Teste do script original: com o DDL original, só venda e pedido_compra existiam. O script terminou com **"Importação concluída com sucesso!"**, mas:

- `SELECT COUNT(*) FROM venda` retornou **0** (planilha: 33), e o script ainda imprimiu "33 registros inseridos";
- `pedido_compra` recebeu as 29 linhas, mas com **data_pedido e data_entrega NULL em todas**.

| Erro | Efeito | Correção |
| --- | --- | --- |
| `excel_para_data` só convertia número serial do Excel (`int(valor)`). O pandas já entrega `Timestamp`, então `int()` falhava e o `except` devolvia `None` sem avisar. | Todas as datas viravam NULL. Venda (data NOT NULL) perdia 100% das linhas; pedidos e entradas entravam sem data. | `para_data()` aceita Timestamp/datetime, serial numérico e texto; data inválida gera erro visível. |
| `except: conn.rollback()` dentro do laço | Um erro desfazia todas as linhas anteriores ainda sem commit, e não só a linha com problema. | `SAVEPOINT` por linha: só a linha com erro é descartada, com o número da linha da planilha no log. |
| Mensagem `print(f"{len(df)} registros inseridos")` | Mostrava as linhas lidas como se fossem inseridas (dizia 33 com 0 no banco). | Conta inseridas e rejeitadas, e no final compara `SELECT COUNT(*)` do banco com a planilha. |
| `ON CONFLICT ... DO NOTHING` | Duplicatas sumiam sem aviso. Também não funciona no MySQL. | Removido: duplicata vira linha rejeitada e aparece no log. |
| produtos_filial: lê `row["idproduto"]` mas insere em `produto_id`/`descricao`, que não existiam no DDL (`decricao`) | Todas as linhas falhavam. | DDL corrigido; mapeamento explícito `idproduto` → `produto_id`. |
| produtos_filial: `idfornecedor` "F8" inserido em coluna `int4` | Erro de tipo em todas as linhas. | `id_fornecedor()` converte "F8" → 8. |
| fornecedor: `ON CONFLICT (idfornecedor)` com PK `(idforncedor, idproduto)` | Erro: não há constraint única correspondente. | DDL corrigido. |
| pedido_compra: `df.iloc[:, :12]` renomeia as colunas por posição | Se a ordem das colunas mudar, os dados entram trocados sem aviso. | Seleção pelo nome do cabeçalho, com aviso das colunas extras ignoradas. |
| pedido_compra: `qtde_pendente` podia ficar negativa | Pendência negativa quando entregue > pedido. | `max(pedida − entregue, 0)`. |
| Senha `"1234"` fixa no código | Senha versionada no Git. | Variáveis de ambiente (`DB_PASSWORD` etc.). |
| Comentário "porta do MySQL 3006" | Informação errada. | Porta padrão do MySQL é 3306, usada quando `SGBD=mysql`. |
| Ordem de importação | fornecedor precisa vir antes de produtos e pedidos por causa das FKs. | Ordem mantida e documentada. |

## Tratamentos aplicados aos dados

- **Datas:** `Timestamp` → `date`; também aceita serial do Excel e texto `AAAA-MM-DD` / `DD/MM/AAAA`.
- **Horário:** normalizado para `HH:MM:SS`; vazio vira `00:00:00` (default do DDL).
- **IDs inteiros:** `pedido_id`, `item`, `ordem_compra`, `filial_id`. Se vier valor com casa decimal, a linha é rejeitada, em vez de truncada.
- **Fornecedor:** "F8" → 8 (o original vai para `codigo_origem`), igualando ao `fornecedor_id` numérico do pedido.
- **Texto:** `strip()` e vazio → NULL.
- **pedido_compra:** 11 colunas sem cabeçalho ignoradas (com aviso); `qtde_pendente` calculada.
- **Linhas totalmente vazias** são descartadas.
- **Nada foi "consertado" no conteúdo** (datas incoerentes, produtos sem cadastro etc.). Esses casos foram importados como vieram e listados na Parte 4 para o cliente decidir. Corrigir dado de negócio sem o cliente seria inventar informação.

## Conferência final

Saída do `scripts/importar.py` corrigido (PostgreSQL 16; o mesmo resultado no MariaDB com `01_ddl_mysql.sql`):

| Tabela | Linhas na planilha | Linhas no banco |
| --- | --- | --- |
| fornecedor | 20 | 20 |
| produtos_filial | 20 | 20 |
| pedido_compra | 29 | 29 |
| entradas_mercadoria | 20 | 20 |
| venda | 33 | 33 |

```sql
SELECT 'venda', COUNT(*) FROM venda UNION ALL
SELECT 'pedido_compra', COUNT(*) FROM pedido_compra UNION ALL
SELECT 'entradas_mercadoria', COUNT(*) FROM entradas_mercadoria UNION ALL
SELECT 'produtos_filial', COUNT(*) FROM produtos_filial UNION ALL
SELECT 'fornecedor', COUNT(*) FROM fornecedor;
```

Também conferi que nenhuma data ficou nula: `SELECT COUNT(*) FROM pedido_compra WHERE data_pedido IS NULL` → 0.
