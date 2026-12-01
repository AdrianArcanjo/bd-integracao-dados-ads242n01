-- 03_transformacoes
-- Nome: Adrian Arcanjo Araujo (2377866)
-- SGBD: PostgreSQL

-- ===================================================================
-- 3.1 + 3.2  Concatenação "produto_id - descricao" e datas em DD/MM/YYYY
--     "Onde houver" descrição: sem descrição, mostra só o código
--     (CONCAT_WS ignora NULL, então não sobra um " - " pendurado).
--     A descrição vem do próprio pedido; se estiver vazia, vem do cadastro.
-- ===================================================================

-- Pedidos de compra
SELECT
    CONCAT_WS(' - ', pc.produto_id,
              NULLIF(TRIM(COALESCE(pc.descricao_produto, pf.descricao)), '')) AS produto,
    pc.qtde_pedida                               AS "Qtde Requisitada",
    TO_CHAR(pc.data_pedido,  'DD/MM/YYYY')       AS "Data Solicitação",
    TO_CHAR(pc.data_entrega, 'DD/MM/YYYY')       AS "Data Entrega"
FROM pedido_compra pc
LEFT JOIN produtos_filial pf
       ON pf.produto_id = pc.produto_id AND pf.filial_id = pc.filial_id
ORDER BY pc.data_pedido, pc.produto_id;

-- Vendas (a tabela venda não tem descrição, que vem do cadastro quando existe)
SELECT
    CONCAT_WS(' - ', v.produto_id, pf.descricao) AS produto,
    v.qtde_vendida,
    v.valor_unitario,
    TO_CHAR(v.data_emissao, 'DD/MM/YYYY')        AS data_emissao
FROM venda v
LEFT JOIN produtos_filial pf
       ON pf.produto_id = v.produto_id AND pf.filial_id = v.filial_id
ORDER BY v.data_emissao, v.produto_id;

-- Produtos (cadastro)
SELECT CONCAT_WS(' - ', produto_id, descricao) AS produto,
       filial_id, estoque, preco_venda, idfornecedor
FROM produtos_filial
ORDER BY filial_id, produto_id;


-- ===================================================================
-- 3.3 Só os produtos requisitados MAIS DE 10 VEZES no período
--
-- INTERPRETAÇÃO DE "mais de 10 vezes":
--   Na base, nenhum produto tem mais de 2 pedidos. Se "vezes" fosse o número
--   de pedidos (COUNT(*) > 10), a consulta voltaria vazia (ver a consulta
--   alternativa abaixo, que prova isso).
--   O exemplo do enunciado ("12345 - Detergente | 15 | 01/01/2025") mostra a
--   coluna "Qtde Requisitada" = 15. Por isso interpretei como a QUANTIDADE
--   TOTAL requisitada do produto no período > 10 unidades.
--   Mostro uma linha por produto e data de solicitação, como no exemplo,
--   somando os pedidos do mesmo dia.
--   Nesta base, todos os 20 produtos passam no filtro: o menor total é o
--   P3, com 12 unidades. O filtro continua necessário para dados reais.
--   Período: parametrizado no CTE "periodo". Por padrão, toda a base
--   (01/01/2025 a 31/03/2025). Para analisar só fevereiro, troque as datas.
-- ===================================================================
WITH periodo AS (
    SELECT DATE '2025-01-01' AS ini, DATE '2025-04-01' AS fim   -- fim exclusivo
),
pedidos AS (
    SELECT pc.*
    FROM pedido_compra pc, periodo p
    WHERE pc.data_pedido >= p.ini AND pc.data_pedido < p.fim
),
produtos_mais_10 AS (
    SELECT produto_id
    FROM pedidos
    GROUP BY produto_id
    HAVING SUM(qtde_pedida) > 10
)
SELECT
    CONCAT_WS(' - ', pd.produto_id, MAX(pd.descricao_produto)) AS "Produto",
    SUM(pd.qtde_pedida)                                        AS "Qtde Requisitada",
    TO_CHAR(pd.data_pedido, 'DD/MM/YYYY')                      AS "Data Solicitação"
FROM pedidos pd
JOIN produtos_mais_10 m ON m.produto_id = pd.produto_id
GROUP BY pd.produto_id, pd.data_pedido
ORDER BY pd.data_pedido, pd.produto_id;

-- Alternativa (interpretação "número de pedidos > 10"): retorna 0 linhas nesta base.
SELECT produto_id, COUNT(*) AS qtde_pedidos
FROM pedido_compra
GROUP BY produto_id
HAVING COUNT(*) > 10;


-- ===================================================================
-- 3.4 Trigger: gera automaticamente um novo idfornecedor NUMÉRICO
--     em produtos_filial, já relacionado com a tabela fornecedor.
--
--  Regra: ao inserir (ou atualizar) um produto SEM idfornecedor, a trigger
--  pega o próximo número da sequence, cria o fornecedor correspondente
--  (razão social provisória, para o cadastro completar depois) e grava o id
--  no produto. Assim a FK produtos_filial -> fornecedor nunca quebra.
--  Se o produto já vem com idfornecedor, nada muda e a FK valida o valor.
-- ===================================================================
CREATE SEQUENCE IF NOT EXISTS fornecedor_idfornecedor_seq OWNED BY fornecedor.idfornecedor;

-- Alinha a sequence com os ids já importados (F1 a F20 -> 1 a 20)
SELECT setval('fornecedor_idfornecedor_seq',
              COALESCE((SELECT MAX(idfornecedor) FROM fornecedor), 0) + 1, false);

-- Inserção manual em fornecedor também passa a usar a sequence
ALTER TABLE fornecedor
    ALTER COLUMN idfornecedor SET DEFAULT nextval('fornecedor_idfornecedor_seq');

CREATE OR REPLACE FUNCTION fn_gera_idfornecedor()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_id int4;
BEGIN
    IF NEW.idfornecedor IS NULL THEN
        v_id := nextval('fornecedor_idfornecedor_seq');

        INSERT INTO fornecedor (idfornecedor, codigo_origem, razao_social)
        VALUES (v_id, 'F' || v_id,
                'FORNECEDOR A CADASTRAR (produto ' || NEW.produto_id || ')');

        NEW.idfornecedor := v_id;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_produtos_gera_idfornecedor ON produtos_filial;
CREATE TRIGGER trg_produtos_gera_idfornecedor
BEFORE INSERT OR UPDATE OF idfornecedor ON produtos_filial
FOR EACH ROW
EXECUTE FUNCTION fn_gera_idfornecedor();

-- Teste da trigger (roda dentro de transação e desfaz no final)
BEGIN;
INSERT INTO produtos_filial (filial_id, produto_id, descricao, estoque, preco_venda)
VALUES (1, '12345', 'Detergente', 10, 3.99);          -- sem idfornecedor

SELECT pf.produto_id, pf.descricao, pf.idfornecedor, f.razao_social
FROM produtos_filial pf
JOIN fornecedor f ON f.idfornecedor = pf.idfornecedor
WHERE pf.produto_id = '12345';                          -- espera idfornecedor = 21
ROLLBACK;
