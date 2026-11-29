# MEMORY — mémoire partagée du projet

Version **1.0** — arrêtée le **2026-11-29**.
Portée : noyau CachyOS/BORE pour Lenovo V15 IGL, et l'infrastructure d'agents qui l'entoure.
Public : tout agent ou humain qui reprend le travail (WorkBuddy, équipe OpenBot, sessions futures).

**Règle de vérité** : un fait mesuré cite sa preuve ; un fait non mesuré porte `NON VÉRIFIÉ`. Rien n'est affirmé sur la foi d'une impression.

Chronologie détaillée : [`docs/JOURNAL.md`](docs/JOURNAL.md).

---

## 1. Les projets

| Projet | État au 29/11/2026 | Où |
|---|---|---|
| **Noyau CachyOS 7.3.5-2 + BORE** pour Lenovo V15 IGL (Celeron N4020) | Kit de build complet livré et publié ; **aucun boot réel ni banc avant/après** | ce dépôt |
| **OpenBot** (équipe d'agents) | 0.81.2, en ligne, 14 rôles, tous sur un modèle rapide | hôte distant, pas le PC |
| **MausBot** | opérationnel, a produit le kit noyau en 1 h 20 | hôte distant, pas le PC |
| **agent-bridge** | **abandonné** le 26/11 au profit d'OpenBot ; relais HTTP, 92 tests, CI verte au 24/11 | dépôt privé, non maintenu |

## 2. Matériel cible

Lenovo V15 IGL (82C3) : **Celeron N4020** (Goldmont Plus, 2C/2T, 4 Mo L2, UHD 600, 6 W), 8 Go soudés, SSD 238 Go dont ~148 Go d'une partition Linux à préserver (double démarrage voulu). CachyOS, noyaux `7.3.5-2-cachyos` et `-bore` installés.

## 3. Décisions durables

1. **Aucun service permanent sur le PC** — tout ce qui tourne en continu vit sur un hôte distant ; le PC n'est qu'une cible d'exécution.
2. **Aucune clé dans git, ni dans une note de mémoire** — fichier `600` uniquement.
3. **Noyau : un commit = une intention** (topologie, timer/preempt, compression, I/O, power/GPU, allègement).
4. **Rollback écrit avant l'essai** — entrée de démarrage séparée, jamais d'écrasement du noyau courant.
5. **Pas de gain annoncé sans banc** — QEMU ne prouve pas une bootabilité réelle.
6. **Ne pas brûler de quota pour mesurer** — sondes à 1 token, jamais de balayage qui épuise un pool gratuit.

## 4. Noyau — ce qui est livré

- `PKGBUILD` reproductible (`olddefconfig` à la build, sha256 figés).
- `config` finale **12 849 lignes** + version annotée ligne par ligne.
- 6 fichiers `.ops` : `0001-topology`, `0002-timer-preempt`, `0003-compression` (zstd seul), `0004-io` (adios par défaut, BFQ conservé), `0005-power-gpu` (i915, USB autosuspend 10 s, XEN off), `0006-slim-debug-net`.
- Patch BORE vendor `patches/vendor/0001-bore-cachy-7.3.patch` ; série de commits dans `patches/series/`.
- Fichiers runtime : `99-i915-n4020.conf`, `99-n4020-sysctl.conf`, `99-n4020-sata-alpm.rules`, preset mkinitcpio.
- Docs : `BUILD-INSTALL.md`, `CONFIG-ANNOTATED.md`, `ROLLBACK.md`, `BENCHMARKS.md`, `benchmarks/bench.sh`.

**Faits vérifiés en amont** : le patch BORE tel quel ne compile pas (`normalized_sysctl_sched_base_slice` absent) ; le correctif `fair.c` régénéré est identique octet pour octet à celui qui a compilé. `bore.o` compile. Un build antérieur démarre en QEMU (ext4, btrfs, nvme, `sched_bore: 1`).

**NON VÉRIFIÉ** : boot sur la machine réelle, gain de latence, gain d'autonomie, état de Secure Boot (`mokutil --sb-state` jamais lancé).

## 5. Agents — état mesuré au 29/11

- OpenBot **0.81.2**, en ligne, 14 rôles actifs, tous positionnés sur `kumo/anthropic/claude-opus-5-5:free` — **2,74 s** de premier token. Alternative moins chère en latence : `coarena/deepseek-v4-1-flash` à **0,77 s**.
- Le goulot identifié venait d'un fournisseur à **26,6 s** ; il a été écarté du rôle par défaut.
- `opencode.json` : **21 fournisseurs**. Sur 85 modèles testés par appel réel à 1 token, **19 seulement répondent**.
- Pièges vérifiés, à ne pas refaire : `/models` qui répond 200 alors que l'appel réel renvoie 402 ; `/v1/chat/completions` désactivé chez un fournisseur qui n'accepte que `/v1/responses` (d'où un proxy de traduction local) ; erreur 403 Cloudflare 1010 = IP refusée, pas clé invalide ; pools « N requêtes » qui s'épuisent si on les sonde toutes les 10 minutes.

## 6. Backlog priorisé

1. **Banc noyau réel** : build, installation à côté de l'existant, mesure avant/après (latence, autonomie, température). Tout le reste du projet noyau en dépend.
2. **Secure Boot** : `mokutil --sb-state` avant toute installation.
3. **Sync du dépôt sur la machine** (`~/Projets/`) — bloqué par l'indisponibilité du PC au 29/11.
4. **Historique lisible** : découper `patches/series/` en commits séparés si le dépôt doit servir de référence pédagogique.
5. **Mémoire** : version expurgée de la mémoire locale consolidée, et tenue à jour de ce fichier à chaque session.

## 7. Non vérifié, à ne pas présenter comme acquis

Aucun boot réel du noyau N4020 ; aucun gain chiffré ; Docker jamais construit pour agent-bridge ; aucun worker réel branché sur agent-bridge ; rendu rempli des interfaces jamais observé (captures en état vide) ; quota réel du fournisseur principal invérifiable faute d'API de solde.

## 8. Ce qui n'est pas dans ce document

Ni clés, ni jetons, ni mots de passe, ni adresses d'infrastructure privées, ni comptes. Ces éléments vivent dans des fichiers `600` sur la machine de Thierry. **Une mémoire qui stocke des secrets est une fuite en attente** : les accès se redonnent, ils ne se recopient pas.

## 9. Comment mettre à jour

- Une entrée par session dans `docs/JOURNAL.md` (date, fait, preuve).
- Ce fichier ne change que sur un fait structurant : nouveau projet, décision durable, état d'un projet qui bascule.
- Toute correction d'un chiffre doit citer la mesure qui l'a produite.

## Historique des versions

| Version | Date | Changement |
|---|---|---|
| 1.0 | 2026-11-29 | Première version partagée : fusion de la fiche consolidée du 24/11 et du journal 15→29/11 ; ajout OpenBot, MausBot et du kit noyau |
