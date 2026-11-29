#!/usr/bin/env python3
"""Valide une .config contre l'arbre Kconfig réel (kconfiglib) :
- signale les symboles inconnus du fichier .config
- normalise (résolution des dépendances) via write_config
- compare les valeurs demandées vs finales pour les symboles passés en argument (ops files)
Usage: validate_config.py <Kconfig-racine> <config-entree> <config-sortie> [ops...]
"""
import sys, re, io, contextlib
import kconfiglib

tree, cfg_in, cfg_out = sys.argv[1], sys.argv[2], sys.argv[3]
ops_files = sys.argv[4:]

kconf = kconfiglib.Kconfig(tree, warn_to_stderr=True)

# symboles demandés par les fichiers .ops (pour le rapport demandé-vs-final)
requested = {}
for f in ops_files:
    for line in open(f):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 1)
        op = parts[0]
        arg = parts[1] if len(parts) > 1 else ""
        if op in ("-e", "-m"):
            requested[arg.split()[0]] = "y" if op == "-e" else "m"
        elif op == "-d":
            requested[arg.split()[0]] = "n"
        elif op == "--set-val":
            s = arg.split()
            requested[s[0]] = s[1]
        elif op == "--set-str":
            s = arg.split(None, 1)
            requested[s[0]] = s[1].strip('"')

buf = io.StringIO()
with contextlib.redirect_stderr(buf):
    kconf.load_config(cfg_in, replace=True)
warn = buf.getvalue()
unknown = sorted(set(re.findall(r"unknown symbol '?([A-Za-z0-9_]+)'?", warn)))
# kconfiglib: warning format "warning: <file>:<line>: attempt to assign the value ... to the unknown symbol 'X'"
unknown = sorted(set(re.findall(r"unknown symbol '([^']+)'", warn)))
print("== symboles inconnus dans la config (absents du Kconfig 7.3.5) :")
for u in unknown:
    print("  UNKNOWN:", u)
if not unknown:
    print("  aucun")

kconf.write_config(cfg_out)
print("== config normalisée écrite :", cfg_out)

print("== vérification demandé -> final (écarts = dépendances non satisfaites) :")
bad = 0
for name, want in sorted(requested.items()):
    sym = kconf.syms.get(name)
    if sym is None:
        print(f"  {name}: N'EXISTE PAS dans l'arbre")
        bad += 1
        continue
    got = sym.str_value
    if want in ("y", "m", "n"):
        ok = (got == want)
    else:
        ok = (got == f'"{want}"' or got == want)
    if not ok:
        print(f"  {name}: demandé={want} final={got}")
        bad += 1
print(f"== {bad} écart(s)" if bad else "== tous les symboles demandés ont leur valeur finale conforme")
sys.exit(1 if (bad or unknown) else 0)
