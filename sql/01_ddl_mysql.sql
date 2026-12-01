-- DDL corrigido para MySQL 8 (testado também em MariaDB)
-- Autor: Adrian Arcanjo Araujo (2377866)
--
-- Mesmas correções do 01_ddl_postgres.sql e mais as adaptações de sintaxe para MySQL:
--  * sem o schema "public." (no MySQL, schema = database; rode antes: USE loja;)
--  * sem os casts do PostgreSQL ('00:00:00'::character varying)
--  * int8/int4/float8 trocados pelos nomes padrão do MySQL (BIGINT/INT/DECIMAL)
--  * ENGINE=InnoDB e utf8mb4 para FKs e acentuação
--  * Em MySQL, coluna de PK não pode ser declarada NULL (filial_id em produtos_filial)

-- CREATE DATABASE IF NOT EXISTS loja CHARACTER SET utf8mb4;
-- USE loja;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS venda;
DROP TABLE IF EXISTS entradas_mercadoria;
DROP TABLE IF EXISTS pedido_compra;
DROP TABLE IF EXISTS produtos_filial;
DROP TABLE IF EXISTS fornecedor;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE fornecedor (
    idfornecedor   INT           NOT NULL,
    codigo_origem  VARCHAR(25)   NULL,
    razao_social   VARCHAR(255)  NOT NULL,
    CONSTRAINT fornecedor_pkey PRIMARY KEY (idfornecedor)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE produtos_filial (
    filial_id      INT            NOT NULL,
    produto_id     VARCHAR(25)    NOT NULL,
    descricao      VARCHAR(255)   NOT NULL,
    estoque        DECIMAL(14,3)  NOT NULL DEFAULT 0,
    preco_unitario DECIMAL(12,4)  NOT NULL DEFAULT 0,
    preco_compra   DECIMAL(12,4)  NOT NULL DEFAULT 0,
    preco_venda    DECIMAL(12,4)  NOT NULL DEFAULT 0,
    idfornecedor   INT            NULL,
    CONSTRAINT produtos_filial_pkey PRIMARY KEY (filial_id, produto_id),
    CONSTRAINT produtos_filial_fornecedor_fk FOREIGN KEY (idfornecedor)
        REFERENCES fornecedor (idfornecedor)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE pedido_compra (
    pedido_id         BIGINT         NOT NULL,
    data_pedido       DATE           NULL,
    item              INT            NOT NULL DEFAULT 1,
    produto_id        VARCHAR(25)    NOT NULL,
    descricao_produto VARCHAR(255)   NULL,
    ordem_compra      BIGINT         NOT NULL DEFAULT 0,
    qtde_pedida       DECIMAL(14,3)  NULL,
    filial_id         INT            NULL,
    data_entrega      DATE           NULL,
    qtde_entregue     DECIMAL(14,3)  NOT NULL DEFAULT 0,
    qtde_pendente     DECIMAL(14,3)  NOT NULL DEFAULT 0,
    preco_compra      DECIMAL(12,4)  NULL DEFAULT 0,
    fornecedor_id     INT            NULL,
    CONSTRAINT pedido_compra_pkey PRIMARY KEY (pedido_id, produto_id, item),
    INDEX ix_pedido_compra_ordem (ordem_compra, produto_id),
    CONSTRAINT pedido_compra_fornecedor_fk FOREIGN KEY (fornecedor_id)
        REFERENCES fornecedor (idfornecedor)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE entradas_mercadoria (
    data_entrada      DATE           NULL,
    nro_nfe           VARCHAR(255)   NOT NULL,
    item              INT            NOT NULL DEFAULT 1,
    produto_id        VARCHAR(25)    NOT NULL,
    descricao_produto VARCHAR(255)   NULL,
    ordem_compra      BIGINT         NOT NULL DEFAULT 0,
    qtde_recebida     DECIMAL(14,3)  NULL,
    filial_id         INT            NULL,
    custo_unitario    DECIMAL(12,4)  NOT NULL DEFAULT 0,
    CONSTRAINT entradas_mercadoria_pkey PRIMARY KEY (ordem_compra, item, produto_id, nro_nfe)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE venda (
    venda_id       BIGINT         NOT NULL,
    data_emissao   DATE           NOT NULL,
    horariomov     VARCHAR(8)     NOT NULL DEFAULT '00:00:00',
    produto_id     VARCHAR(25)    NOT NULL DEFAULT '',
    qtde_vendida   DECIMAL(14,3)  NULL,
    valor_unitario DECIMAL(12,4)  NOT NULL DEFAULT 0,
    filial_id      BIGINT         NOT NULL DEFAULT 1,
    item           INT            NOT NULL DEFAULT 0,
    unidade_medida VARCHAR(3)     NULL,
    CONSTRAINT pk_venda PRIMARY KEY (filial_id, venda_id, data_emissao, produto_id, item, horariomov)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
