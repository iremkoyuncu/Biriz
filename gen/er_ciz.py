"""information_schema'dan ER diyagramı (Graphviz) üretir: python3 er_ciz.py > er.dot"""
import subprocess, html
def q(sql):
    r = subprocess.run(["mysql", "-uroot", "--default-character-set=utf8mb4", "-N", "-B", "biriz", "-e", sql], capture_output=True, text=True, check=True)
    return [l.split("\t") for l in r.stdout.strip().splitlines()]
cols = q("""SELECT c.table_name, c.column_name, c.column_type, c.column_key, c.is_nullable
            FROM information_schema.columns c JOIN information_schema.tables t USING (table_schema, table_name)
            WHERE c.table_schema='biriz' AND t.table_type='BASE TABLE' ORDER BY c.table_name, c.ordinal_position""")
fks = q("""SELECT table_name, column_name, referenced_table_name FROM information_schema.key_column_usage
           WHERE table_schema='biriz' AND referenced_table_name IS NOT NULL""")
fkset = {(t, c) for t, c, _ in fks}
grp = {"Konum": ["il", "ilce"], "Günlük dayanışma": ["isletme", "urun_kategori", "urun", "stok_parti", "stok_hareketi", "askida_urun", "askida_teslim"],
       "Kişiler": ["kullanici", "gonullu"], "Afet modu": ["afet_olayi", "afet_bolge", "toplanma_alani", "barinma", "gorev"],
       "Talep ve bağış": ["ihtiyac_talebi", "bagis", "teslimat"]}
renk = {"Konum": "#6b7a76", "Günlük dayanışma": "#1d7a5f", "Kişiler": "#3b5b92", "Afet modu": "#b42318", "Talep ve bağış": "#c25e1a"}
tab = {}
for t, c, ty, k, n in cols: tab.setdefault(t, []).append((c, ty, k, n))
print('digraph ER { graph [rankdir=LR, splines=true, nodesep=0.35, ranksep=0.9, fontname="Helvetica", bgcolor="white", pad=0.3];')
print(' node [shape=plaintext, fontname="Helvetica"]; edge [color="#7a8a85", arrowhead=crow, arrowtail=tee, dir=both, penwidth=1.1];')
for i, (g, ts) in enumerate(grp.items()):
    print(f' subgraph cluster_{i} {{ label="{g}"; fontsize=18; fontcolor="{renk[g]}"; style="rounded,dashed"; color="{renk[g]}";')
    for t in ts:
        rows = "".join(
            f'<TR><TD ALIGN="LEFT">{"<B>" if k=="PRI" else ""}{html.escape(c)}{"</B>" if k=="PRI" else ""}</TD>'
            f'<TD ALIGN="LEFT"><FONT COLOR="#6b7a76">{html.escape(ty.split("(")[0] if ty.startswith("enum") else ty)}</FONT></TD>'
            f'<TD><FONT COLOR="#c25e1a">{(("PK " if k=="PRI" else "") + ("FK " if (t,c) in fkset else "") + ("UQ" if k=="UNI" else "")).strip() or " "}</FONT></TD></TR>'
            for c, ty, k, n in tab[t])
        print(f'  {t} [label=<<TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" CELLPADDING="3" COLOR="{renk[g]}">'
              f'<TR><TD COLSPAN="3" BGCOLOR="{renk[g]}"><FONT COLOR="white" POINT-SIZE="15"><B>{t}</B></FONT></TD></TR>{rows}</TABLE>>];')
    print(" }")
for t, c, r in fks: print(f' {r} -> {t};')
print("}")
