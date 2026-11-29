# Journal du projet — noyau BORE/N4020 et agents

Mémoire durable, versionnée avec le code. Tenue à jour à chaque session.
Dernière mise à jour : **2026-11-29**.

Règle de lecture : ce qui est écrit ici a été **mesuré** ; ce qui n'a pas pu l'être est marqué *(non vérifié)*.

---

## 1. Le matériel et la cible

- Lenovo V15 IGL (82C3) : **Celeron N4020** (Goldmont Plus, 2 cœurs / 2 threads, 4 Mo L2, UHD 600, TDP 6 W), 8 Go soudés, SSD 238 Go — dont environ 148 Go occupés par une partition Linux à **préserver** (double démarrage voulu).
- Système : **CachyOS**, noyau `7.3.5-2-cachyos` et `7.3.5-2-cachyos-bore` installés.
- Objectif du projet noyau : latence et consommation, sans jamais mettre le démarrage en péril ; le nouveau noyau s'installe **à côté** de l'existant.

## 2. Chronologie

| Date | Fait marquant |
|---|---|
| 15/11 | Réglages Windows de la machine (Brave, autostart nettoyé, plan d'alimentation AC min 73 % / DC 5 %). Pic mesuré 2741 MHz en boost=1 ; boost=4 stable à 1068 MHz. |
| 16/11 | `@bytedance/doubao-cli` 2.36.2 installé côté Linux ; scripts `activer-acces-agent.sh` et `configurer-zram-zstd.sh` livrés ; npm `allow-scripts` bloque le postinstall. *(non vérifié sur la machine)* |
| 17/11 | `lier-agent.sh` v2 exécuté sur `cachyos-x8664` : sshd sur 0.0.0.0:22, clé publique en place, mot de passe désactivé. IP publique 92.142.37.146:22 injoignable → contournement par `bore.pub`. |
| 18/11 | Build v4 sur l'instabox `omarchy-tx9x` (BORE + goldmont-plus, O3, HZ=1000) : `bzImage` lié à 23:43. |
| 19/11 | `equipe-v13.py` : 7,4 s contre 165,5 s de référence (≈22×) ; modules v3 restaurés (141 Mo). |
| 20/11 | Démarrage v3 mesuré à **23,08 s** ; v6 `bzImage` 15 Mo ; durcissement Firefox (uBlock forcé), `90-net-boost.conf`. |
| 21/11 | `bore.pub:51735` opérationnel (sshd en 127.0.0.1 only) ; source `cachyos-7.3.5-2.tar.gz` 258 Mo (`sha256 bb22ad99…`) ; patch BORE 45 273 o, 14 fichiers. |
| 22/11 | Constat clé : `linux-cachyos` standard **n'a pas** `SCHED_BORE`, seul `linux-cachyos-bore` l'a (écart : `SCHED_BORE=y` + `MIN_BASE_SLICE_NS=1600000`). `CONFIG_X86_NATIVE_CPU` vérifié actif. Dépôt GitHub créé, commit `e19ea93`. |
| 23/11 | Patchs + dossier consolidé publiés ; `agent-bridge` (42 tests) ; clés d'équipe dans `cles.env` (600). Token GitHub `repo` utilisé pour créer le dépôt. |
| 24/11 | `agent-bridge` UI v3.1 : 150 tests, 2 ignorés, couverture 69 %. |
| 25/11 | `team_ui.py` « entreprise verte », 156 tests OK ; aucune API payante consommée. |
| 26/11 | **Abandon d'agent-bridge**, bascule sur OpenBot ; première install sur `box-cachyos` via `bore.pub:51736` (Xvfb :99). |
| 27/11 | OpenBot sur Replicas `bonjour` ; audit de 21 clés (gemini-4-hydrogen retenu). |
| 28/11 | OpenBot **et** MausBot ne vivent plus que sur Replicas ; tunnel cloudflared révoqué → preview natif `8799-09ebafabbda3.replicas.dev` ; accès PC via ntfy. |
| 29/11 | 21 providers dans `opencode.json` ; 19 modèles sur 85 réellement verts ; OpenBot 0.81.2, 14 rôles sur `kumo` Opus (2,74 s) ; MausBot produit le kit noyau (7 commits) ; kit sauvegardé hors du workspace et poussé sur GitHub (`9e6609e`, 49 fichiers). |

## 3. Décisions prises (et pourquoi)

1. **Aucun service permanent sur le PC** : MausBot, OpenBot et les tunnels vivent sur Replicas ; le PC reste une cible d'exécution.
2. **Clés API : fichier 600 uniquement**, jamais dans git, jamais dans une note de mémoire.
3. **Noyau : un commit = une intention** (topologie, timer/preempt, compression, I/O, power/GPU, allègement).
4. **Rollback toujours écrit avant l'essai** : `docs/ROLLBACK.md`, nouvel entrée Limine, jamais d'écrasement du noyau courant.
5. **La mesure avant l'affirmation** : toute optimisation annoncée sans banc est marquée non vérifiée.
6. **MausBot mis en veille quand il n'a rien à faire** : son `modelSelection` est sur `kumo/anthropic/claude-opus-5-5:free` pour ne pas brûler les quotas payants.

## 4. Le kit de build N4020 (livré le 29/11)

- `PKGBUILD` reproductible, `config` finale de 12 849 lignes + version annotée.
- 6 fichiers `.ops` : `0001-topology`, `0002-timer-preempt`, `0003-compression`, `0004-io`, `0005-power-gpu`, `0006-slim-debug-net`.
- Patch BORE vendor (`patches/vendor/0001-bore-cachy-7.3.patch`), série de commits dans `patches/series/`.
- Fichiers runtime : `99-i915-n4020.conf`, `99-n4020-sysctl.conf`, `99-n4020-sata-alpm.rules`, preset mkinitcpio.
- Docs : `BUILD-INSTALL.md`, `CONFIG-ANNOTATED.md`, `ROLLBACK.md`, `BENCHMARKS.md`, plus `benchmarks/bench.sh`.
- **Non fait** : build réel sur la machine et relevé avant/après. Tant que ce banc n'a pas tourné, aucun gain n'est affirmé.

## 5. Mémoire locale consolidée (`Doubao.memoire/`)

Un dossier de mémoire tenu à la main existe dans l'espace de travail :
`/home/user/Doubao/chats/38453821987974402/Doubao.memoire/` — 16 fiches, 1 010 lignes, créé le 22/11/2026, dernière mise à jour le 25/11/2026.

- Fiche de référence : `15-memoire-unifiee-2026-11-24.md` (état des projets, chiffres mesurés, refus, backlog, chemins).
- Thèmes : préférences, machine, noyau, accès SSH, quotas, à-faire, runbook infra, équipe IA et clés.
- Archives datées : `09` à `14` (état conversation, correctifs agent-bridge, inventaire fichiers, interface et essaims, réconciliation, backlog).

**Volontairement absent du dépôt public** : la fiche `08` décrit l'emplacement des clés et le runbook d'accès. Une version expurgée peut être publiée si besoin.

## 6. Trous connus de cette mémoire

- **Avant le 14/11/2026 : aucune trace** dans les notes quotidiennes ; le dossier `Doubao.memoire/` ne remonte pas plus haut (créé le 22/11). Les environnements antérieurs ont été réinitialisés (le 23/11 a effacé `/tmp`). Tout ce qui précède n'existe plus que dans la tête de Thierry.
- Confusion historique non levée : `uname -r` a renvoyé `5.10.198-android13-…` dans une session alors que `/usr/lib/modules` contient bien `7.3.5-2-cachyos-bore`. Interprétation retenue : artefact de namespace, noyau réel = 7.3.5-2 BORE *(non vérifié au reboot)*.

## 7. Où trouver quoi

- Kit noyau : ce dépôt. Archive : `noyau-livrables/bore-cachy-n4020.tar.gz` côté espace de travail, copie sûre `/opt/noyau-livrables/` sur le serveur.
- État des fournisseurs et clés : `openbot-etat/keys-test-2026-11-29.md`.
- Accès PC : `acces-pc.md` (relais `pcn` sur le serveur).
- Rapports : `synthese-100-agents.md`, `dossier-consolide-noyau-bore.md`, `CONTEXT-noyau.md`.
