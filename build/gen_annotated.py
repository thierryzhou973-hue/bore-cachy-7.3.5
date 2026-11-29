#!/usr/bin/env python3
"""Génère une config annotée : pour chaque symbole modifié par les .ops,
insère les commentaires du fichier .ops correspondant avant la ligne du symbole.
Usage: gen_annotated.py <config-finale> <sortie> <ops...>"""
import sys, re

cfg_in, cfg_out = sys.argv[1], sys.argv[2]
ops_files = sys.argv[3:]

# symbole -> liste de commentaires (du fichier ops qui le touche en dernier)
comments = {}
for f in ops_files:
    buf = []
    for line in open(f):
        s = line.rstrip("\n")
        if s.lstrip().startswith("#"):
            buf.append(s.lstrip()[1:].strip())
            continue
        if not s.strip():
            continue
        parts = s.split()
        op = parts[0]
        if op in ("-e", "-d", "-m", "-u", "--set-val", "--set-str", "-E", "-D", "-M"):
            sym = parts[1]
            if buf:
                comments.setdefault(sym, []).extend(buf)
        buf = []

out = []
for line in open(cfg_in):
    m = re.match(r"^(CONFIG_([A-Z0-9_]+)=|# CONFIG_([A-Z0-9_]+) is not set)", line.strip())
    if m:
        sym = m.group(2) or m.group(3)
        if sym in comments:
            for c in comments[sym]:
                out.append(f"# {c}\n")
    out.append(line if line.endswith("\n") else line + "\n")

open(cfg_out, "w").writelines(out)
print(f"annotée écrite : {cfg_out} ({sum(len(v) for v in comments.values())} lignes de commentaires, {len(comments)} symboles annotés)")
