-- 02_consultas
-- Nome: Adrian Arcanjo Araujo (2377866)
-- SGBD: PostgreSQL (rodar depois de 01_ddl_postgres.sql + scripts/importar.py)

-- ===================================================================
-- 2.1 Consumo por produto em fevereiro de 2025
--     Total vendido em quantidade e em R$ (qtde_vendida * valor_unitario).
--     Período fechado/aberto [2025-02-01, 2025-03-01), que usa índice e
--     não depende do último dia do mês.
--     LEFT JOIN no cadastro: vendas de produtos sem cadastro (P21 a P28)
--     não podem sumir do total. Elas aparecem com a descrição marcada.
-- ===================================================================
SELECT
    v.produto_id,
    COALESCE(p.descricao, '(produto sem cadastro)')      AS descricao,
    SUM(v.qtde_vendida)                                   AS qtde_total,
    ROUND(SUM(v.qtde_vendida * v.valor_unitario), 2)      AS valor_total_rs,
    COUNT(*)                                              AS qtde_vendas
FROM venda v
LEFT JOIN produtos_filial p
       ON p.produto_id = v.produto_id
      AND p.filial_id  = v.filial_id
WHERE v.data_emissao >= DATE '2025-02-01'
  AND v.data_emissao <  DATE '2025-03-01'
GROUP BY v.produto_id, p.descricao
ORDER BY valor_total_rs DESC;

-- Total geral do mês (para conferir com o somatório acima)
SELECT SUM(qtde_vendida)                              AS qtde_total_fev,
       ROUND(SUM(qtde_vendida * valor_unitario), 2)   AS valor_total_fev
FROM venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01';


-- ===================================================================
-- 2.2 Produtos requisitados e não recebidos
--     A entrada se liga ao pedido por ordem_compra (e produto_id).
--     O recebido é a soma de entradas_mercadoria.qtde_recebida, que vem da nota fiscal.
--     Não usei pedido_compra.qtde_entregue porque, na planilha, ele não bate
--     com as notas (ver Parte 4).
--     Pedido com ordem_compra = 0 não tem vínculo com nenhuma entrada, então
--     conta como não recebido.
--     Status:
--       NÃO RECEBIDO     -> nenhuma entrada para a ordem/produto
--       RECEBIDO PARCIAL -> recebeu menos que o pedido
-- ===================================================================
WITH recebido AS (
    SELECT ordem_compra, produto_id, SUM(qtde_recebida) AS qtde_recebida
    FROM entradas_mercadoria
    WHERE ordem_compra <> 0
    GROUP BY ordem_compra, produto_id
)
SELECT
    pc.pedido_id,
    pc.ordem_compra,
    pc.produto_id,
    pc.descricao_produto,
    pc.data_pedido,
    pc.qtde_pedida,
    COALESCE(r.qtde_recebida, 0)                    AS qtde_recebida,
    pc.qtde_pedida - COALESCE(r.qtde_recebida, 0)   AS qtde_faltante,
    CASE WHEN r.qtde_recebida IS NULL THEN 'NÃO RECEBIDO'
         ELSE 'RECEBIDO PARCIAL' END                AS status
FROM pedido_compra pc
LEFT JOIN recebido r
       ON r.ordem_compra = pc.ordem_compra
      AND r.produto_id   = pc.produto_id
WHERE COALESCE(r.qtde_recebida, 0) < pc.qtde_pedida
ORDER BY status DESC, pc.produto_id, pc.pedido_id;

-- Visão resumida por produto (somente "nunca recebido": nenhuma entrada vinculada)
SELECT pc.produto_id, pc.descricao_produto,
       COUNT(*)            AS pedidos_sem_entrada,
       SUM(pc.qtde_pedida) AS qtde_pedida
FROM pedido_compra pc
WHERE NOT EXISTS (
    SELECT 1 FROM entradas_mercadoria em
    WHERE em.ordem_compra = pc.ordem_compra
      AND em.produto_id   = pc.produto_id
      AND em.ordem_compra <> 0)
GROUP BY pc.produto_id, pc.descricao_produto
ORDER BY pc.produto_id;
