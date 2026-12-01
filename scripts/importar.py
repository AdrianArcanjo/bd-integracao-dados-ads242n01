"""
Importa dados/base_teste.xlsx para o PostgreSQL (padrão) ou para o MySQL.
Versão corrigida do script do estagiário. Correções descritas em docs/parte1_importacao.md.

Pré-requisito: criar as tabelas com sql/01_ddl_postgres.sql (ou sql/01_ddl_mysql.sql).

Uso:
    pip install pandas openpyxl psycopg2-binary      # (ou pymysql para MySQL)

    # Linux/macOS
    export DB_PASSWORD=sua_senha
    python scripts/importar.py

    # Windows (PowerShell)
    $env:DB_PASSWORD="sua_senha"; python scripts/importar.py

Variáveis de ambiente (todas opcionais, exceto a senha):
    SGBD=postgres|mysql  DB_HOST=localhost  DB_PORT=5432 (MySQL: 3306)
    DB_NAME=loja  DB_USER=postgres  DB_PASSWORD=...  ARQUIVO=dados/base_teste.xlsx
"""
import os
import sys
from datetime import date, datetime, timedelta

import pandas as pd

# ── Configurações (sem senha no código) ──────────────────────────────
SGBD = os.getenv("SGBD", "postgres").lower()
ARQUIVO = os.getenv("ARQUIVO", "dados/base_teste.xlsx")
DB = {
    "host": os.getenv("DB_HOST", "localhost"),
    "port": int(os.getenv("DB_PORT", "3306" if SGBD == "mysql" else "5432")),
    "user": os.getenv("DB_USER", "root" if SGBD == "mysql" else "postgres"),
    "password": os.getenv("DB_PASSWORD", "troque_aqui"),
}
NOME_BANCO = os.getenv("DB_NAME", "loja")


# ── Conversores ──────────────────────────────────────────────────────
def para_data(valor):
    """Aceita datetime/Timestamp (o que o pandas devolve para esta planilha),
    serial numérico do Excel ou texto. O script original só tratava o serial
    numérico e devolvia None para todo o resto, por isso as datas sumiam."""
    if valor is None or pd.isna(valor):
        return None
    if isinstance(valor, (pd.Timestamp, datetime)):
        return valor.date()
    if isinstance(valor, date):
        return valor
    if isinstance(valor, (int, float)):
        return (datetime(1899, 12, 30) + timedelta(days=int(valor))).date()
    texto = str(valor).strip()
    for fmt in ("%Y-%m-%d", "%d/%m/%Y", "%Y-%m-%d %H:%M:%S"):
        try:
            return datetime.strptime(texto, fmt).date()
        except ValueError:
            pass
    raise ValueError(f"data inválida: {valor!r}")


def para_texto(valor):
    if valor is None or pd.isna(valor):
        return None
    texto = str(valor).strip()
    return texto or None


def para_num(valor, padrao=None):
    if valor is None or pd.isna(valor):
        return padrao
    return float(valor)


def para_int(valor, padrao=None):
    if valor is None or pd.isna(valor):
        return padrao
    numero = float(valor)
    if numero != int(numero):
        raise ValueError(f"esperado inteiro, veio {valor!r}")
    return int(numero)


def id_fornecedor(valor):
    """'F8' -> 8 ; 8 -> 8. A planilha mistura os dois formatos."""
    texto = para_texto(valor)
    if texto is None:
        return None
    texto = texto.upper().lstrip("F")
    return para_int(texto)


def horario(valor):
    if valor is None or pd.isna(valor):
        return "00:00:00"
    if hasattr(valor, "strftime"):
        return valor.strftime("%H:%M:%S")
    return str(valor).strip()[:8]


# ── Conexão ──────────────────────────────────────────────────────────
def conectar():
    if SGBD == "mysql":
        import pymysql
        return pymysql.connect(database=NOME_BANCO, **DB)
    import psycopg2
    return psycopg2.connect(dbname=NOME_BANCO, **DB)


def ler_aba(aba, colunas):
    df = pd.read_excel(ARQUIVO, sheet_name=aba)
    df.columns = [str(c).strip() for c in df.columns]
    extras = [c for c in df.columns if c not in colunas]
    if extras:
        preenchidas = int(df[extras].notna().any(axis=1).sum())
        print(f"  AVISO: {len(extras)} colunas fora do layout ignoradas "
              f"({preenchidas} linhas tinham dados nelas)")
    faltando = [c for c in colunas if c not in df.columns]
    if faltando:
        sys.exit(f"  ERRO: aba {aba} sem as colunas {faltando}")
    df = df[colunas].dropna(how="all")          # descarta linhas totalmente vazias
    return df


def importar(conn, tabela, aba, colunas_planilha, colunas_banco, converter):
    print(f"Importando {tabela}...")
    df = ler_aba(aba, colunas_planilha)
    sql = (f"INSERT INTO {tabela} ({', '.join(colunas_banco)}) "
           f"VALUES ({', '.join(['%s'] * len(colunas_banco))})")
    cur = conn.cursor()
    inseridos, rejeitados = 0, []
    for idx, row in df.iterrows():
        linha_excel = idx + 2                    # +1 do cabeçalho, +1 porque o Excel começa em 1
        # SAVEPOINT por linha: um erro descarta só a linha com problema.
        # O original dava conn.rollback() e perdia todas as linhas anteriores ainda sem commit.
        cur.execute("SAVEPOINT sp_linha")
        try:
            cur.execute(sql, converter(row))
            cur.execute("RELEASE SAVEPOINT sp_linha")
            inseridos += 1
        except Exception as e:                   # noqa: BLE001 - registra e segue
            cur.execute("ROLLBACK TO SAVEPOINT sp_linha")
            rejeitados.append((linha_excel, str(e).splitlines()[0]))
    conn.commit()
    print(f"  lidas: {len(df)} | inseridas: {inseridos} | rejeitadas: {len(rejeitados)}")
    for linha, erro in rejeitados:
        print(f"    linha {linha} da planilha: {erro}")
    return len(df), inseridos


def main():
    print(f"Conectando no {SGBD} ({DB['host']}:{DB['port']}/{NOME_BANCO})...")
    conn = conectar()
    resumo = {}

    # 1. FORNECEDOR (primeiro, por causa das FKs)
    resumo["fornecedor"] = importar(
        conn, "fornecedor", "fornecedor",
        ["idfornecedor", "razao_social"],
        ["idfornecedor", "codigo_origem", "razao_social"],
        lambda r: (id_fornecedor(r["idfornecedor"]), para_texto(r["idfornecedor"]),
                   para_texto(r["razao_social"])))

    # 2. PRODUTOS_FILIAL (na planilha a coluna chama "idproduto"; no banco, produto_id)
    resumo["produtos_filial"] = importar(
        conn, "produtos_filial", "produtos_filial",
        ["filial_id", "idproduto", "descricao", "estoque", "preco_unitario",
         "preco_compra", "preco_venda", "idfornecedor"],
        ["filial_id", "produto_id", "descricao", "estoque", "preco_unitario",
         "preco_compra", "preco_venda", "idfornecedor"],
        lambda r: (para_int(r["filial_id"]), para_texto(r["idproduto"]),
                   para_texto(r["descricao"]), para_num(r["estoque"], 0),
                   para_num(r["preco_unitario"], 0), para_num(r["preco_compra"], 0),
                   para_num(r["preco_venda"], 0), id_fornecedor(r["idfornecedor"])))

    # 3. PEDIDO_COMPRA (a planilha não tem qtde_pendente, que é calculada)
    def conv_pedido(r):
        pedida = para_num(r["qtde_pedida"])
        entregue = para_num(r["qtde_entregue"], 0)
        pendente = max((pedida or 0) - entregue, 0)
        return (para_int(r["pedido_id"]), para_data(r["data_pedido"]), para_int(r["item"], 1),
                para_texto(r["produto_id"]), para_texto(r["descricao_produto"]),
                para_int(r["ordem_compra"], 0), pedida, para_int(r["filial_id"]),
                para_data(r["data_entrega"]), entregue, pendente,
                para_num(r["preco_compra"], 0), para_int(r["fornecedor_id"]))

    resumo["pedido_compra"] = importar(
        conn, "pedido_compra", "pedido_compra",
        ["pedido_id", "data_pedido", "item", "produto_id", "descricao_produto",
         "ordem_compra", "qtde_pedida", "filial_id", "data_entrega",
         "qtde_entregue", "preco_compra", "fornecedor_id"],
        ["pedido_id", "data_pedido", "item", "produto_id", "descricao_produto",
         "ordem_compra", "qtde_pedida", "filial_id", "data_entrega",
         "qtde_entregue", "qtde_pendente", "preco_compra", "fornecedor_id"],
        conv_pedido)

    # 4. ENTRADAS_MERCADORIA
    resumo["entradas_mercadoria"] = importar(
        conn, "entradas_mercadoria", "entradas_mercadoria",
        ["data_entrada", "nro_nfe", "item", "produto_id", "descricao_produto",
         "ordem_compra", "qtde_recebida", "filial_id", "custo_unitario"],
        ["data_entrada", "nro_nfe", "item", "produto_id", "descricao_produto",
         "ordem_compra", "qtde_recebida", "filial_id", "custo_unitario"],
        lambda r: (para_data(r["data_entrada"]), para_texto(r["nro_nfe"]), para_int(r["item"], 1),
                   para_texto(r["produto_id"]), para_texto(r["descricao_produto"]),
                   para_int(r["ordem_compra"], 0), para_num(r["qtde_recebida"]),
                   para_int(r["filial_id"]), para_num(r["custo_unitario"], 0)))

    # 5. VENDA
    resumo["venda"] = importar(
        conn, "venda", "venda",
        ["venda_id", "data_emissao", "horariomov", "produto_id", "qtde_vendida",
         "valor_unitario", "filial_id", "item", "unidade_medida"],
        ["venda_id", "data_emissao", "horariomov", "produto_id", "qtde_vendida",
         "valor_unitario", "filial_id", "item", "unidade_medida"],
        lambda r: (para_int(r["venda_id"]), para_data(r["data_emissao"]), horario(r["horariomov"]),
                   para_texto(r["produto_id"]), para_num(r["qtde_vendida"]),
                   para_num(r["valor_unitario"], 0), para_int(r["filial_id"], 1),
                   para_int(r["item"], 0), para_texto(r["unidade_medida"])))

    # Conferência: planilha x banco (SELECT COUNT(*))
    print("\nConferência (planilha x banco):")
    cur = conn.cursor()
    ok = True
    for tabela, (lidas, _) in resumo.items():
        cur.execute(f"SELECT COUNT(*) FROM {tabela}")
        no_banco = cur.fetchone()[0]
        status = "OK" if no_banco == lidas else "DIVERGENTE"
        ok &= status == "OK"
        print(f"  {tabela:<20} planilha={lidas:>3}  banco={no_banco:>3}  {status}")
    conn.close()
    print("\nImportação concluída." if ok else "\nImportação concluída COM DIVERGÊNCIAS.")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
