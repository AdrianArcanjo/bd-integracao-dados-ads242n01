# Parte 4: Roteiro de validação com o cliente (fevereiro/2025)

**Aluno:** Adrian Arcanjo Araujo (2377866)

Objetivo da reunião: mostrar ao cliente que os dados de fevereiro/2025 no banco são **os mesmos** da planilha e do sistema dele, apontar os problemas que vieram na origem e sair com a decisão do cliente sobre cada um. A reunião segue a ordem abaixo: primeiro o que bate, depois o que precisa de decisão.

## 1. Pontos a validar

1. **Volume:** número de registros por tabela igual ao da planilha (consulta A1).
2. **Vendas de fevereiro:** 14 vendas, 14 produtos, 173,22 unidades e **R$ 14.093,17** (A2). O cliente compara com o fechamento do caixa/ERP do mês.
3. **Amostragem por dia:** o cliente escolhe 2 ou 3 dias e confere venda por venda (A3).
4. **Compras de fevereiro:** pedidos feitos e notas que entraram no mês (A4).
5. **Regra de "recebido":** confirmar que a fonte da verdade é a nota fiscal (`entradas_mercadoria`) e não o campo `qtde_entregue` do pedido, que diverge em 18 pedidos (E07).
6. **Vínculo pedido × entrada:** confirmar que a ligação é por `ordem_compra` e decidir o que fazer com os 11 pedidos com ordem 0 (E05) e as 2 notas sem pedido (E03).
7. **Cadastros:** produtos P21 a P28 e filiais 2 e 3 aparecem em vendas, mas não existem no cadastro (E10, E11). As vendas de fevereiro desses produtos somam R$ 3.241,24 (23% do mês).
8. **Regras de negócio:** pode vender fracionado em UN? (E12) Preço de compra maior que o de venda é real? (E14) Qual é o preço de venda válido, `preco_unitario` ou `preco_venda`? (E14)
9. **Fornecedor:** qual vale, o do cadastro do produto ou o do pedido? Divergem em 22 pedidos (E15).
10. **Interpretação das consultas:** confirmar "mais de 10 vezes" (quantidade > 10, ver `03_transformacoes.sql`) e o critério de "não recebido".

## 2. Técnicas para garantir exatidão e precisão

- **Reconciliação de contagem e de totais:** `COUNT(*)` e `SUM()` do banco contra a planilha e contra o relatório do sistema de origem. É o primeiro slide da reunião.
- **Totais de controle por dimensão** (dia, filial, produto): se o total do mês bate, mas um dia não, o erro está localizado.
- **Amostragem:** o cliente sorteia registros e confere campo a campo com o documento original (cupom, NF).
- **Tipos corretos no banco:** `numeric` para dinheiro e quantidade (sem erro de ponto flutuante), `date` para datas, chaves inteiras.
- **Restrições no banco:** PK (impede duplicata), NOT NULL, FK de fornecedor. O que não pôde virar FK por causa dos dados (produto/filial em venda) é monitorado pelas consultas E10 e E11.
- **Importação auditável:** o script registra lidas/inseridas/rejeitadas por tabela, com o número da linha da planilha de cada rejeição, e termina com erro se o banco não bater com a planilha.
- **Regras de consistência como consultas** (Bloco B do `04_validacao.sql`): datas em ordem lógica, recebido ≤ pedido, custo da NF ≈ preço do pedido, cadastros existentes. Rodam a cada nova carga.
- **Não corrigir dado de negócio sem o cliente:** tudo foi importado como veio, e cada divergência vira um item de decisão na reunião, registrado em ata.

## 3. Consultas preparadas para a reunião

Todas em `sql/04_validacao.sql` (PostgreSQL).

| Consulta | O que mostra |
| --- | --- |
| A1 | Linhas por tabela, para comparar com a planilha (33 / 29 / 20 / 20 / 20). |
| A2 | Resumo de vendas de fevereiro: quantidade, faturamento, primeira e última data. |
| A3 | Vendas de fevereiro por dia e filial, para a amostragem. |
| A4 | Pedidos x notas de entrada de fevereiro (quantidade e valor). |
| A5 | Painel com o número de ocorrências de cada regra de qualidade. |
| E01 a E17 | Uma consulta por erro, listando os registros afetados (tabela abaixo). |

Também ficam prontas as consultas da Parte 2 (`02_consultas.sql`: vendas por produto em fevereiro e pedidos não recebidos), que são o que o cliente vai usar no dia a dia.

## Erros encontrados nos dados

Quantidades obtidas rodando `sql/04_validacao.sql` na base importada.

| # | Tabela | Problema | Quantidade | Consulta que mostra |
| --- | --- | --- | --- | --- |
| E01 | pedido_compra | 11 colunas extras sem cabeçalho (M a W), com dados colados/deslocados nas linhas 22 a 30 da planilha | 9 linhas | Log do `importar.py` (aviso de colunas ignoradas) |
| E02 | pedido_compra | Pedidos 21 a 29 repetem produto, data, entrega e preço dos pedidos 12 a 20, com outra quantidade e ordem 0: prováveis duplicados | 9 pares | E02 |
| E03 | entradas_mercadoria | Notas sem pedido correspondente pela ordem_compra (NFE19, NFE20) | 2 | E03 |
| E04 | pedido_compra | Data de entrega anterior à data do pedido (até 48 dias antes) | 20 pedidos | E04 |
| E05 | pedido_compra | ordem_compra = 0, sem vínculo possível com a entrada | 11 pedidos | E05 |
| E06 | pedido × entrada | Quantidade recebida na NF maior que a pedida (ex.: P3 pediu 12, recebeu 88) | 7 | E06 |
| E07 | pedido × entrada | `qtde_entregue` do pedido diferente da quantidade da NF | 18 | E07 |
| E08 | pedido × entrada | Mercadoria entrou antes de o pedido existir | 9 | E08 |
| E09 | pedido × entrada | Custo unitário da NF difere mais de 10% do preço do pedido | 17 | E09 |
| E10 | venda | Produtos sem cadastro (P21 a P28) | 13 vendas | E10 |
| E11 | venda | Filiais 2 e 3 sem cadastro | 4 vendas | E11 |
| E12 | venda | Quantidade fracionada em unidade UN (38,6; 20,04; 2,86; 37,11; 3,11) | 5 | E12 |
| E13 | venda | Vendas com mesmo dia e mesmo valor unitário de outro produto (P21 a P28 copiam preços de P13 a P20) | 7 pares | E13 |
| E14 | produtos_filial | Preço de compra maior que o de venda (P1, P8, P15, P18); `preco_unitario` ≠ `preco_venda` nos 20 produtos | 4 / 20 | E14 |
| E15 | pedido × produto | Fornecedor do pedido diferente do fornecedor do cadastro do produto | 22 pedidos | E15 |
| E16 | fornecedor / produtos | Código de fornecedor em dois formatos ("F8" x 8) | todas | E16 |
| E17 | fornecedor | F14, F15 e F16 sem produto; F7, F18 e F19 com 2 produtos cada | 6 | E17 |

Erros de estrutura (DDL) e do script de importação estão em `docs/parte1_importacao.md`.

## Encaminhamento

Para cada item, a ata da reunião registra a decisão do cliente: **corrigir na origem e reenviar**, **corrigir no banco** (com script versionado) ou **aceitar como está**. Depois das correções, o `04_validacao.sql` roda de novo, e o painel A5 deve zerar ou mostrar só o que foi aceito.
