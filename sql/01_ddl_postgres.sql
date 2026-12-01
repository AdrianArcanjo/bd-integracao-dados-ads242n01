-- DDL corrigido para PostgreSQL
-- Autor: Adrian Arcanjo Araujo (2377866)
--
-- Resumo das correções (detalhes em docs/parte1_importacao.md):
--  * entradas_mercadoria: faltava a coluna ordem_compra, usada na PK e no vínculo com pedido_compra.
--  * produtos_filial: faltava a vírgula antes do CONSTRAINT; a PK citava "idproduto", que não existe
--    (a coluna é produto_id); "decricao" -> descricao; "idfonecedor" -> idfornecedor;
--    filial_id era NULL, mas faz parte da PK (agora NOT NULL).
--  * fornecedor: "idforncedor" -> idfornecedor; a PK citava "idproduto", que não existe nessa tabela.
--  * IDs, item e ordem_compra eram float8 (ponto flutuante em chave primária). Agora são inteiros.
--  * Quantidades e valores monetários passaram de float8 para numeric (sem erro de arredondamento).
--  * idfornecedor padronizado como inteiro nas três tabelas. A planilha usa "F8" em fornecedor e
--    produtos_filial, mas 8 em pedido_compra. O código original fica guardado em fornecedor.codigo_origem.
--  * Foram criadas chaves estrangeiras para fornecedor, que estão íntegras na planilha.
--    Não há FK de venda/pedido para produtos_filial porque a planilha tem vendas de produtos e filiais
--    que não existem no cadastro (P21 a P28, filiais 2 e 3). Isso é tratado na validação (Parte 4)
--    para não perder linhas.

DROP TABLE IF EXISTS public.venda CASCADE;
DROP TABLE IF EXISTS public.entradas_mercadoria CASCADE;
DROP TABLE IF EXISTS public.pedido_compra CASCADE;
DROP TABLE IF EXISTS public.produtos_filial CASCADE;
DROP TABLE IF EXISTS public.fornecedor CASCADE;

CREATE TABLE public.fornecedor (
    idfornecedor   int4         NOT NULL,
    codigo_origem  varchar(25)  NULL,          -- código como veio da planilha (ex.: 'F8')
    razao_social   varchar(255) NOT NULL,
    CONSTRAINT fornecedor_pkey PRIMARY KEY (idfornecedor)
);

CREATE TABLE public.produtos_filial (
    filial_id      int4          NOT NULL,
    produto_id     varchar(25)   NOT NULL,
    descricao      varchar(255)  NOT NULL,
    estoque        numeric(14,3) DEFAULT 0 NOT NULL,
    preco_unitario numeric(12,4) DEFAULT 0 NOT NULL,
    preco_compra   numeric(12,4) DEFAULT 0 NOT NULL,
    preco_venda    numeric(12,4) DEFAULT 0 NOT NULL,
    idfornecedor   int4          NULL,
    CONSTRAINT produtos_filial_pkey PRIMARY KEY (filial_id, produto_id),
    CONSTRAINT produtos_filial_fornecedor_fk FOREIGN KEY (idfornecedor)
        REFERENCES public.fornecedor (idfornecedor)
);

CREATE TABLE public.pedido_compra (
    pedido_id         int8          NOT NULL,
    data_pedido       date          NULL,
    item              int4          DEFAULT 1 NOT NULL,
    produto_id        varchar(25)   NOT NULL,
    descricao_produto varchar(255)  NULL,
    ordem_compra      int8          DEFAULT 0 NOT NULL,
    qtde_pedida       numeric(14,3) NULL,
    filial_id         int4          NULL,
    data_entrega      date          NULL,
    qtde_entregue     numeric(14,3) DEFAULT 0 NOT NULL,
    qtde_pendente     numeric(14,3) DEFAULT 0 NOT NULL,
    preco_compra      numeric(12,4) DEFAULT 0 NULL,
    fornecedor_id     int4          NULL,
    CONSTRAINT pedido_compra_pkey PRIMARY KEY (pedido_id, produto_id, item),
    CONSTRAINT pedido_compra_fornecedor_fk FOREIGN KEY (fornecedor_id)
        REFERENCES public.fornecedor (idfornecedor)
);
CREATE INDEX ix_pedido_compra_ordem ON public.pedido_compra (ordem_compra, produto_id);

CREATE TABLE public.entradas_mercadoria (
    data_entrada      date          NULL,
    nro_nfe           varchar(255)  NOT NULL,
    item              int4          DEFAULT 1 NOT NULL,
    produto_id        varchar(25)   NOT NULL,
    descricao_produto varchar(255)  NULL,
    ordem_compra      int8          DEFAULT 0 NOT NULL,   -- coluna que faltava
    qtde_recebida     numeric(14,3) NULL,
    filial_id         int4          NULL,
    custo_unitario    numeric(12,4) DEFAULT 0 NOT NULL,
    CONSTRAINT entradas_mercadoria_pkey PRIMARY KEY (ordem_compra, item, produto_id, nro_nfe)
);

CREATE TABLE public.venda (
    venda_id       int8          NOT NULL,
    data_emissao   date          NOT NULL,
    horariomov     varchar(8)    DEFAULT '00:00:00' NOT NULL,
    produto_id     varchar(25)   DEFAULT '' NOT NULL,
    qtde_vendida   numeric(14,3) NULL,
    valor_unitario numeric(12,4) DEFAULT 0 NOT NULL,
    filial_id      int8          DEFAULT 1 NOT NULL,
    item           int4          DEFAULT 0 NOT NULL,
    unidade_medida varchar(3)    NULL,
    CONSTRAINT pk_venda PRIMARY KEY (filial_id, venda_id, data_emissao, produto_id, item, horariomov)
);
