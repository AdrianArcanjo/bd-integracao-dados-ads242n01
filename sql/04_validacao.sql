-- 04_validacao
-- Nome: Adrian Arcanjo Araujo (2377866)
-- SGBD: PostgreSQL
-- Consultas prontas para a reunião de validação de fevereiro/2025.
-- Bloco A: conferência de totais (planilha x banco). Bloco B: erros nos dados (E01 a E17).
-- A numeração E01... é a mesma da tabela em docs/parte4_validacao.md.

-- ===================================================================
-- BLOCO A - CONFERÊNCIA COM O CLIENTE
-- ===================================================================

-- A1. Contagem de linhas por tabela (comparar com a planilha: 33/29/20/20/20)
SELECT 'venda' AS tabela, COUNT(*) FROM venda
UNION ALL SELECT 'pedido_compra', COUNT(*) FROM pedido_compra
UNION ALL SELECT 'entradas_mercadoria', COUNT(*) FROM entradas_mercadoria
UNION ALL SELECT 'produtos_filial', COUNT(*) FROM produtos_filial
UNION ALL SELECT 'fornecedor', COUNT(*) FROM fornecedor;

-- A2. Totais de vendas de fevereiro/2025 (o cliente confere com o relatório do caixa/ERP)
SELECT COUNT(*)                                      AS qtde_vendas,
       COUNT(DISTINCT produto_id)                    AS produtos_vendidos,
       SUM(qtde_vendida)                             AS qtde_total,
       ROUND(SUM(qtde_vendida * valor_unitario), 2)  AS faturamento_rs,
       MIN(data_emissao) AS primeira, MAX(data_emissao) AS ultima
FROM venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01';

-- A3. Vendas de fevereiro por dia (amostragem: o cliente escolhe um dia e confere)
SELECT TO_CHAR(data_emissao, 'DD/MM/YYYY') AS dia, filial_id,
       COUNT(*) AS vendas, ROUND(SUM(qtde_vendida * valor_unitario), 2) AS total_rs
FROM venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01'
GROUP BY data_emissao, filial_id
ORDER BY data_emissao;

-- A4. Compras de fevereiro/2025: pedidos, entradas (NF) e valores
SELECT 'pedidos'  AS origem, COUNT(*) AS linhas, SUM(qtde_pedida) AS qtde,
       ROUND(SUM(qtde_pedida * preco_compra), 2) AS valor_rs
FROM pedido_compra
WHERE data_pedido >= DATE '2025-02-01' AND data_pedido < DATE '2025-03-01'
UNION ALL
SELECT 'entradas (NF)', COUNT(*), SUM(qtde_recebida),
       ROUND(SUM(qtde_recebida * custo_unitario), 2)
FROM entradas_mercadoria
WHERE data_entrada >= DATE '2025-02-01' AND data_entrada < DATE '2025-03-01';

-- A5. Resumo de qualidade: quantos registros caem em cada regra (painel da reunião)
SELECT 'E04 entrega antes do pedido' AS regra, COUNT(*) AS ocorrencias
  FROM pedido_compra WHERE data_entrega < data_pedido
UNION ALL SELECT 'E05 pedido com ordem_compra = 0', COUNT(*)
  FROM pedido_compra WHERE ordem_compra = 0
UNION ALL SELECT 'E10 venda de produto sem cadastro', COUNT(*)
  FROM venda v WHERE NOT EXISTS (SELECT 1 FROM produtos_filial p WHERE p.produto_id = v.produto_id)
UNION ALL SELECT 'E11 venda em filial sem cadastro', COUNT(*)
  FROM venda v WHERE NOT EXISTS (SELECT 1 FROM produtos_filial p WHERE p.filial_id = v.filial_id)
UNION ALL SELECT 'E12 qtde fracionada em UN', COUNT(*)
  FROM venda WHERE unidade_medida = 'UN' AND qtde_vendida <> TRUNC(qtde_vendida)
UNION ALL SELECT 'E14 preço de compra > preço de venda', COUNT(*)
  FROM produtos_filial WHERE preco_compra > preco_venda;


-- ===================================================================
-- BLOCO B - ERROS ENCONTRADOS NOS DADOS
-- ===================================================================

-- E01. pedido_compra: a aba tem 11 colunas extras sem cabeçalho (M a W),
--      preenchidas nas linhas 22 a 30 da planilha (pedidos 21 a 29).
--      Não dá para ver no banco porque o script descarta essas colunas e avisa.
--      Evidência: "AVISO: 11 colunas fora do layout ignoradas (9 linhas...)"
--      na saída de scripts/importar.py.

-- E02. pedido_compra: pedidos 21 a 29 repetem produto, data do pedido, data de
--      entrega e preço de pedidos anteriores, só com outra quantidade e
--      ordem_compra = 0. Parecem lançamentos duplicados.
SELECT a.pedido_id AS pedido_original, b.pedido_id AS pedido_suspeito,
       a.produto_id, a.data_pedido, a.qtde_pedida AS qtde_original,
       b.qtde_pedida AS qtde_suspeito, a.ordem_compra, b.ordem_compra AS ordem_suspeito
FROM pedido_compra a
JOIN pedido_compra b
  ON  b.produto_id   = a.produto_id
  AND b.data_pedido  = a.data_pedido
  AND b.data_entrega IS NOT DISTINCT FROM a.data_entrega
  AND b.preco_compra = a.preco_compra
  AND b.pedido_id    > a.pedido_id
ORDER BY a.produto_id;

-- E03. Entradas (NF) sem pedido de compra correspondente pela ordem_compra
--      (NFE19 e NFE20: os pedidos 19 e 20 estão com ordem_compra = 0).
SELECT em.*
FROM entradas_mercadoria em
WHERE NOT EXISTS (SELECT 1 FROM pedido_compra pc
                  WHERE pc.ordem_compra = em.ordem_compra
                    AND pc.produto_id   = em.produto_id);

-- E04. Data de entrega anterior à data do pedido
SELECT pedido_id, produto_id, data_pedido, data_entrega,
       data_entrega - data_pedido AS dias
FROM pedido_compra
WHERE data_entrega < data_pedido
ORDER BY dias;

-- E05. Pedidos com ordem_compra = 0 (sem vínculo possível com a entrada)
SELECT pedido_id, produto_id, data_pedido, qtde_pedida, ordem_compra
FROM pedido_compra
WHERE ordem_compra = 0
ORDER BY pedido_id;

-- E06. Recebido na NF maior que o pedido
SELECT pc.pedido_id, pc.produto_id, pc.qtde_pedida, em.qtde_recebida,
       em.qtde_recebida - pc.qtde_pedida AS excesso
FROM pedido_compra pc
JOIN entradas_mercadoria em
  ON em.ordem_compra = pc.ordem_compra AND em.produto_id = pc.produto_id
WHERE em.qtde_recebida > pc.qtde_pedida
ORDER BY excesso DESC;

-- E07. qtde_entregue do pedido não bate com a quantidade da NF de entrada
SELECT pc.pedido_id, pc.produto_id, pc.qtde_entregue AS entregue_no_pedido,
       em.qtde_recebida AS recebida_na_nf
FROM pedido_compra pc
JOIN entradas_mercadoria em
  ON em.ordem_compra = pc.ordem_compra AND em.produto_id = pc.produto_id
WHERE em.qtde_recebida <> pc.qtde_entregue
ORDER BY pc.pedido_id;

-- E08. Mercadoria que entrou ANTES de o pedido ser feito
SELECT pc.pedido_id, pc.produto_id, pc.data_pedido, em.data_entrada, em.nro_nfe
FROM pedido_compra pc
JOIN entradas_mercadoria em
  ON em.ordem_compra = pc.ordem_compra AND em.produto_id = pc.produto_id
WHERE em.data_entrada < pc.data_pedido
ORDER BY pc.pedido_id;

-- E09. Custo da NF diferente do preço de compra negociado no pedido (> 10%)
SELECT pc.pedido_id, pc.produto_id, pc.preco_compra, em.custo_unitario,
       ROUND((em.custo_unitario / NULLIF(pc.preco_compra, 0) - 1) * 100, 1) AS variacao_pct
FROM pedido_compra pc
JOIN entradas_mercadoria em
  ON em.ordem_compra = pc.ordem_compra AND em.produto_id = pc.produto_id
WHERE ABS(em.custo_unitario - pc.preco_compra) > pc.preco_compra * 0.10
ORDER BY ABS(em.custo_unitario / NULLIF(pc.preco_compra, 0) - 1) DESC;

-- E10. Vendas de produtos que não existem no cadastro (P21 a P28)
SELECT v.venda_id, v.produto_id, v.filial_id, v.data_emissao, v.qtde_vendida
FROM venda v
WHERE NOT EXISTS (SELECT 1 FROM produtos_filial p WHERE p.produto_id = v.produto_id)
ORDER BY v.produto_id, v.data_emissao;

-- E11. Vendas em filiais sem cadastro (o cadastro só tem a filial 1)
SELECT v.filial_id, COUNT(*) AS vendas
FROM venda v
WHERE NOT EXISTS (SELECT 1 FROM produtos_filial p WHERE p.filial_id = v.filial_id)
GROUP BY v.filial_id;

-- E12. Quantidade fracionada em produto vendido por unidade (UN)
SELECT venda_id, produto_id, qtde_vendida, unidade_medida, data_emissao
FROM venda
WHERE unidade_medida = 'UN' AND qtde_vendida <> TRUNC(qtde_vendida);

-- E13. Vendas que parecem cópia de outras: mesmo dia, mesmo valor unitário e
--      produto diferente (P21 a P28 copiam os preços de P13 a P20)
SELECT a.venda_id, a.produto_id, b.venda_id AS venda_copia, b.produto_id AS produto_copia,
       a.data_emissao, a.valor_unitario
FROM venda a
JOIN venda b
  ON b.data_emissao = a.data_emissao AND b.valor_unitario = a.valor_unitario
 AND b.venda_id > a.venda_id AND b.produto_id <> a.produto_id
ORDER BY a.data_emissao;

-- E14. Preço de compra maior que o de venda (margem negativa) e
--      preco_unitario diferente de preco_venda (qual é o preço de venda real?)
SELECT produto_id, preco_compra, preco_venda, preco_unitario,
       ROUND(preco_venda - preco_compra, 2) AS margem
FROM produtos_filial
WHERE preco_compra > preco_venda
ORDER BY margem;

-- E15. Fornecedor do cadastro do produto diferente do fornecedor do pedido de compra
SELECT pc.pedido_id, pc.produto_id, pc.fornecedor_id AS fornecedor_no_pedido,
       pf.idfornecedor AS fornecedor_no_cadastro
FROM pedido_compra pc
JOIN produtos_filial pf ON pf.produto_id = pc.produto_id AND pf.filial_id = pc.filial_id
WHERE pc.fornecedor_id IS DISTINCT FROM pf.idfornecedor
ORDER BY pc.pedido_id;

-- E16. Código de fornecedor em formatos diferentes: 'F8' em fornecedor/produtos e
--      8 em pedido_compra. Corrigido na importação; a origem fica em codigo_origem.
SELECT idfornecedor, codigo_origem, razao_social FROM fornecedor ORDER BY idfornecedor;

-- E17. Fornecedores sem nenhum produto vinculado, ou com mais de um
SELECT f.idfornecedor, f.razao_social, COUNT(pf.produto_id) AS produtos
FROM fornecedor f
LEFT JOIN produtos_filial pf ON pf.idfornecedor = f.idfornecedor
GROUP BY f.idfornecedor, f.razao_social
HAVING COUNT(pf.produto_id) <> 1
ORDER BY produtos, f.idfornecedor;
