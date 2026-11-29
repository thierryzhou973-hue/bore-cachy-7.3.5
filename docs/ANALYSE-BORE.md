# Analyse ligne par ligne — patch BORE CachyOS 7.3.5-2 (N4020)

Généré le 29/11/2026 20:32 UTC par la passerelle pool (mseek/apinex/freeai). Chaque section est une lecture de diff ; ce qui nest pas visible dans le patch est marqué NON VÉRIFIÉ.

## Sommaire
- [00-include_linux_sched.h.md](00-include_linux_sched.h.md)
- [01-include_linux_sched_bore.h.md](01-include_linux_sched_bore.h.md)
- [02-init_Kconfig.md](02-init_Kconfig.md)
- [03-kernel_Kconfig.hz.md](03-kernel_Kconfig.hz.md)
- [04-kernel_exit.c.md](04-kernel_exit.c.md)
- [05-kernel_fork.c.md](05-kernel_fork.c.md)
- [06-kernel_futex_waitwake.c.md](06-kernel_futex_waitwake.c.md)
- [07-kernel_sched_Makefile.md](07-kernel_sched_Makefile.md)
- [08-kernel_sched_bore.c.md](08-kernel_sched_bore.c.md)
- [09-kernel_sched_build_utility.c.md](09-kernel_sched_build_utility.c.md)
- [10-kernel_sched_core.c.md](10-kernel_sched_core.c.md)
- [11-kernel_sched_debug.c.md](11-kernel_sched_debug.c.md)
- [12-kernel_sched_fair.c.md](12-kernel_sched_fair.c.md)
- [13-kernel_sched_sched.h.md](13-kernel_sched_sched.h.md)
- [99-kernel_sched_bore.c.md](99-kernel_sched_bore.c.md)
- [99-kernel_sched_build_utility.c.md](99-kernel_sched_build_utility.c.md)
- [99-kernel_sched_core.c.md](99-kernel_sched_core.c.md)
- [99-kernel_sched_fair.c.md](99-kernel_sched_fair.c.md)
- [99-kernel_sched_sched.h.md](99-kernel_sched_sched.h.md)


---

# include/linux/sched.h

Voici l'analyse détaillée du diff pour le fichier `include/linux/sched.h`, dans le contexte d'un processeur Celeron N4020 (architecture Goldmont, 2 cœurs, faible puissance de calcul, priorité à l'efficacité énergétique et à la latence faible).

### Hunk 1 : Définition des structures `bore_bc` et `bore_ctx`

```c
+#ifdef CONFIG_SCHED_BORE
+#define BORE_BC_TIMESTAMP_SHIFT 16
+
+struct bore_bc {
+	union {
+		struct {
+			u64		timestamp:	48;
+			u64		penalty:	16;
+		};
+		u64			value;
+	};
+};
+
+struct bore_ctx {
+	u64				burst_time;
+	u64				credit_sleep;
+	u16				prev_penalty;
+	u16				curr_penalty;
+	u16				penalty;
+	bool			stop_update;
+	bool			futex_waiting;
+	struct bore_bc	subtree;
+	struct bore_bc	group;
+};
+#endif /* CONFIG_SCHED_BORE */
```

#### 1. Ce que fait le code
Ce bloc introduit la structure de données principale pour le scheduler BORE (Better Operating Responsiveness Engine).
- **`struct bore_bc`** : Une structure compacte utilisant une union pour stocker un timestamp (48 bits) et une pénalité (16 bits) dans un seul `u64`. Cela permet des opérations atomiques ou des comparaisons rapides sur une seule valeur 64 bits.
- **`struct bore_ctx`** : Le contexte par tâche (`task_struct`) qui stocke l'état de l'algorithme BORE.
    - `burst_time`, `credit_sleep` : Gestion de la "batterie" de priorité basée sur l'activité récente et les temps d'inactivité.
    - `prev_penalty`, `curr_penalty`, `penalty` : Mécanisme de pénalité pour éviter qu'une tâche CPU-intensive ne monopolise le CPU (anti-starvation).
    - `stop_update`, `futex_waiting` : Drapeaux d'état pour optimiser les mises à jour de scheduler.
    - `subtree`, `group` : Probablement utilisés pour la propagation des pénalités ou la gestion hiérarchique des groupes de tâches (CFS-like ou BORE-specific hierarchy).

#### 2. Variables et structures touchées
- Ajout de deux nouvelles structures : `bore_bc` et `bore_ctx`.
- Ajout d'une macro `BORE_BC_TIMESTAMP_SHIFT` (bien que non utilisée explicitement dans ce hunk, elle suggère un décalage de bits pour l'extraction).
- Ces structures sont conditionnelles à `CONFIG_SCHED_BORE`.

#### 3. Risques de régression
- **Taille de `task_struct`** : L'ajout de `struct bore_ctx` augmente la taille de `task_struct`.
    - Calcul approximatif :
        - `u64` (8 bytes) x 2 = 16 bytes
        - `u16` (2 bytes) x 3 = 6 bytes
        - `bool` (1 byte) x 2 = 2 bytes (avec padding possible)
        - `struct bore_bc` x 2 = 16 bytes (2 x 8 bytes)
        - Total brut : ~34-40 bytes selon l'alignement.
    - Sur un système avec beaucoup de processus (ex: serveur léger), cela augmente la mémoire RAM consommée par les descripteurs de processus. Sur un Celeron N4020 avec peu de RAM (souvent 4-8 Go), cela peut être significatif si des milliers de processus sont créés.
- **Alignement mémoire** : L'ajout de champs `bool` et `u16` peut modifier l'alignement des champs suivants dans `task_struct`, potentiellement augmentant la taille globale de la structure par padding. Cela doit être vérifié pour éviter une inflation inattendue.

#### 4. Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
- **Avantage potentiel** : BORE est conçu pour améliorer la réactivité des tâches interactives. Sur un CPU faible, la réactivité perçue (ouverture d'applications, réponse UI) est cruciale. La gestion fine des pénalités peut aider à éviter qu'un fond de tâche ne bloque l'interface.
- **Inconvénient potentiel** :
    - **Surcharge CPU** : Les opérations sur `bore_ctx` (lectures/écritures de `u64`, comparaisons) ajoutent une surcharge à chaque changement de contexte ou événement scheduler. Sur un Goldmont à 1.1 GHz, chaque cycle compte.
    - **Utilisation de la mémoire cache L2** : 4 Mo de L2 est modeste. L'augmentation de la taille de `task_struct` signifie que moins de descripteurs de processus tiennent dans le cache. Cela peut augmenter les "cache misses" lors de la planification, dégradant les performances globales si le nombre de processus est élevé.
    - **Latence** : Si l'algorithme BORE est trop complexe, il peut augmenter la latence de planification (scheduler latency), ce qui est critique sur un CPU faible.

#### 5. NON VERIFIE
- **Alignement exact de `task_struct`** : Il faut vérifier la taille totale de `task_struct` avant et après ce patch pour confirmer l'impact mémoire.
- **Utilisation de `BORE_BC_TIMESTAMP_SHIFT`** : Cette macro est définie mais non utilisée dans ce hunk. Son utilisation réelle dans le code du scheduler doit être vérifiée.
- **Sémantique de `subtree` et `group`** : Le but exact de ces deux champs `bore_bc` n'est pas évident sans le code du scheduler. Sont-ils utilisés pour la propagation de pénalité ? Pour la gestion de groupes CFS ?
- **Impact sur la fragmentation de la mémoire** : L'augmentation de la taille de `task_struct` peut affecter la fragmentation de la mémoire pour les objets de petite taille.

---

### Hunk 2 : Intégration de `bore_ctx` dans `task_struct`

```c
+#ifdef CONFIG_SCHED_BORE
+	struct bore_ctx			bore;
+#endif /* CONFIG_SCHED_BORE */
 	const struct sched_class	*sched_class;
```

#### 1. Ce que fait le code
Ce code insère le membre `bore` de type `struct bore_ctx` directement dans la structure `task_struct`, juste avant le pointeur `sched_class`. Cela permet au scheduler BORE d'accéder rapidement à son contexte par tâche.

#### 2. Variables et structures touchées
- `task_struct` : Ajout du membre `bore`.
- Positionnement : Juste avant `sched_class`. Cela peut influencer l'alignement de `sched_class` (qui est un pointeur, 8 bytes sur 64-bit).

#### 3. Risques de régression
- **Ordre des membres** : L'ordre des membres dans `task_struct` est critique pour la compatibilité binaire et l'alignement.
    - Si `bore` est ajouté avant `sched_class`, cela peut modifier l'offset de `sched_class`.
    - Si `bore` contient des champs qui ne sont pas alignés sur 8 bytes, cela peut forcer un padding avant `sched_class` ou après `bore`, augmentant la taille de `task_struct`.
- **Initialisation** : Le code ne montre pas l'initialisation de `bore`. Si `bore` n'est pas initialisé correctement à la création de la tâche, cela peut mener à un comportement indéfini (ex: pénalité initiale incorrecte).

#### 4. Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
- **Localité des données** : En plaçant `bore` près de `sched_class`, on s

---

# include/linux/sched/bore.h

Voici l'analyse ligne par ligne (ou par bloc logique) du diff fourni pour le fichier `include/linux/sched/bore.h`.

### Contexte Global
Ce fichier est un **nouveau fichier d'en-tête** (`new file mode 100644`). Il définit l'interface publique du scheduler BORE (Burst-Oriented Response Enhancer). Il expose des variables globales, des pointeurs de fonctions et des macros qui seront implémentées ailleurs dans le code source du noyau.

---

### Bloc 1 : En-têtes et Définitions de Base

```c
+#ifndef _KERNEL_SCHED_BORE_H
+#define _KERNEL_SCHED_BORE_H
+
+#include <linux/sched.h>
+#include <linux/sched/cputime.h>
+#include <linux/atomic.h>
+#include <linux/list.h>
+#include <linux/rcupdate.h>
+#include <linux/jump_label.h>
```

*   **Ce que fait le code** : Inclusion des dépendances standards du sous-système de planification. `jump_label.h` est crucial pour les "static keys" (optimisation de branche à chaud).
*   **Variables/Structures** : Aucune locale. Dépendances externes.
*   **Risque de régression** : Faible. Ajout d'en-têtes standard.
*   **Effet sur Celeron N4020 (2c/4Mo L2)** : L'inclusion de `rcupdate.h` et `atomic.h` peut augmenter légèrement la taille de l'image noyau et le temps de compilation, mais l'impact à l'exécution est nul ici.
*   **NON VERIFIE** : L'ordre des includes n'a pas d'impact fonctionnel ici, mais une mauvaise dépendance circulaire pourrait causer des échecs de compilation (NON VERIFIE dans ce diff seul).

### Bloc 2 : Identité et Version

```c
+#define SCHED_BORE_AUTHOR   "Masahito Suzuki"
+#define SCHED_BORE_PROGNAME "BORE CPU Scheduler modification"
+
+#define SCHED_BORE_VERSION  "7.0.0"
```

*   **Ce que fait le code** : Définition de métadonnées pour le débogage et l'identification du patch.
*   **Variables/Structures** : Macros constantes.
*   **Risque de régression** : Nul.
*   **Effet sur Celeron N4020** : Nul.
*   **NON VERIFIE** : La version "7.0.0" suggère une évolution majeure par rapport aux versions précédentes (souvent 6.x). La compatibilité avec les structures de données internes du noyau cible n'est pas vérifiable ici.

### Bloc 3 : Variables Globales de Configuration (Static Keys & Tunables)

```c
+extern u8   __read_mostly sched_bore;
+DECLARE_STATIC_KEY_TRUE(sched_bore_key);
+extern u8   __read_mostly sched_burst_inherit_type;
+extern u8   __read_mostly sched_burst_smoothness;
+extern u8   __read_mostly sched_burst_penalty_offset;
+extern uint __read_mostly sched_burst_penalty_scale;
+extern uint __read_mostly sched_burst_cache_lifetime;
+extern u8   __read_mostly sched_burst_protect_slice_lv;
```

*   **Ce que fait le code** : Déclare les variables de configuration globales du scheduler BORE.
    *   `sched_bore` : Drapeau booléen activant/désactivant le scheduler.
    *   `sched_bore_key` : Static key associée. `DECLARE_STATIC_KEY_TRUE` signifie que par défaut, le code BORE est actif.
    *   Les autres variables (`burst_inherit_type`, `smoothness`, `penalty_*`, `cache_lifetime`, `protect_slice_lv`) contrôlent la logique de "burst" (rafale) et de pénalité.
    *   `__read_mostly` : Indique que ces variables sont rarement modifiées après le démarrage, optimisant le cache CPU.
*   **Variables/Structures** : Variables globales `u8` et `uint`.
*   **Risque de régression** :
    *   Si ces variables ne sont pas initialisées correctement dans le fichier `.c` correspondant, le comportement sera aléatoire.
    *   L'utilisation de `static keys` nécessite une synchronisation correcte.
*   **Effet sur Celeron N4020 (2c/4Mo L2)** :
    *   **Positif** : `__read_mostly` est bénéfique pour un petit cache L2 (4 Mo). Cela réduit les conflits de cache sur les variables de configuration.
    *   **Positif** : Les `static keys` permettent de désactiver le code BORE à froid avec un coût de branche quasi nul, ce qui est idéal pour les systèmes embarqués ou à faible consommation si le scheduler est désactivé.
*   **NON VERIFIE** : Les valeurs par défaut de ces variables (définies dans le `.c`) ne sont pas visibles. Une valeur par défaut inadaptée (ex: `penalty_scale` trop élevé) pourrait pénaliser les tâches légères sur un processeur faible.

### Bloc 4 : Variables de Crédits et Static Keys Secondaires

```c
+extern uint __read_mostly sched_credit_cap_us;
+DECLARE_STATIC_KEY_FALSE(sched_credit_key);
```

*   **Ce que fait le code** :
    *   `sched_credit_cap_us` : Limite de temps de crédit (en microsecondes).
    *   `sched_credit_key` : Static key initialement fausse (désactivée). Elle active probablement une logique de "credit-based scheduling" ou de protection de slice.
*   **Variables/Structures** : Variable globale `uint`, Static key.
*   **Risque de régression** : Faible, à condition que la logique associée soit robuste.
*   **Effet sur Celeron N4020** :
    *   La gestion fine des crédits peut aider à maintenir la réactivité des tâches interactives sur un CPU à faible IPC, mais une configuration trop stricte (`credit_cap_us` trop bas) pourrait augmenter la latence de préemption.
*   **NON VERIFIE** : La signification exacte de `sched_credit_cap_us` et son interaction avec les autres pénalités n'est pas visible.

### Bloc 5 : Déclarations de Fonctions Externes (API BORE)

```c
+extern void bore_note_sleep(struct task_struct *p, u64 now);
+extern u64  bore_credit_ns(struct task_struct *p);
```

*   **Ce que fait le code** :
    *   `bore_note_sleep` : Notifie le scheduler qu'une tâche s'est mise en veille. Crucial pour la réactivité (boost de priorité après réveil).
    *   `bore_credit_ns` : Récupère le crédit restant d'une tâche en nanosecondes.
*   **Variables/Structures** : Manipule `task_struct` (`p`).
*   **Risque de régression** :
    *   `bore_note_sleep` est appelé lors des transitions d'état. Si elle est trop lourde, elle augmente la latence d'interruption.
*   **Effet sur Celeron N4020** :
    *   La réactivité au réveil est critique sur les petits cœurs. Une implémentation efficace de `bore_note_sleep` améliore la sensation de fluidité.
*   **NON VERIFIE** : La complexité algorithmique de `bore_note_sleep` et `bore_credit_ns` n'est pas visible. Si elles font des allocations mémoire ou des verrous lourds, c'est un risque majeur de latence.

### Bloc 6 : Autres Static Keys

```c
+DECLARE_STATIC_KEY_TRUE(sched_burst_protect_slice_cond_key);
+DECLARE_STATIC_KEY_FALSE(sched_burst_protect_slice_prefer_key);

---

# init/Kconfig

# Analyse du diff : `init/Kconfig`

## Contexte
Ce diff modifie le fichier de configuration du noyau Linux (`Kconfig`). Il n'ajoute pas de code exécutable directement, mais définit une nouvelle option de compilation (`config SCHED_BORE`). Cette option permet d'activer ou de désactiver le scheduler BORE lors de la compilation du noyau.

---

## Hunk 1 : Ajout de la configuration `SCHED_BORE`

```diff
+config SCHED_BORE
+	bool "Burst-Oriented Response Enhancer"
+	default y
+	help
+	  In Desktop and Mobile computing, one might prefer interactive
+	  tasks to keep responsive no matter what they run in the background.
+
+	  Enabling this kernel feature modifies the scheduler to discriminate
+	  tasks by their burst time (runtime since it last went sleeping or
+	  yielding state) and prioritize those that run less bursty.
+	  Such tasks usually include window compositor, widgets backend,
+	  terminal emulator, video playback, games and so on.
+	  With a little impact to scheduling fairness, it may improve
+	  responsiveness especially under heavy background workload.
+
+	  If unsure, say Y here.
```

### Ce que fait le code
- **Ajout d'une nouvelle option de configuration booléenne** nommée `SCHED_BORE`.
- **Nom affiché** : "Burst-Oriented Response Enhancer".
- **Valeur par défaut** : `y` (activé par défaut). Cela signifie que si l'utilisateur ne spécifie pas explicitement `CONFIG_SCHED_BORE=n` dans sa configuration, le scheduler BORE sera compilé et activé.
- **Documentation** : Le bloc `help` explique que cette option vise à améliorer la réactivité des tâches interactives (bureau/mobile) en les priorisant par rapport aux tâches de fond, en se basant sur leur "temps de rafale" (burst time).

### Variables et structures touchées
- **Variable de configuration noyau** : `CONFIG_SCHED_BORE`.
- Cette variable sera utilisée dans les fichiers sources C (probablement `kernel/sched/`) via des directives `#ifdef CONFIG_SCHED_BORE` pour compiler conditionnellement le code du scheduler BORE.
- Aucune structure de données runtime n'est modifiée ici, car il s'agit uniquement de métadonnées de compilation.

### Risques de régression
- **Risque faible à moyen** :
  - **Risque de compilation** : Si d'autres parties du code (fichiers `.c`) ne sont pas correctement protégées par `#ifdef CONFIG_SCHED_BORE`, la compilation peut échouer si cette option est activée mais que le code associé est absent ou incomplet.
  - **Risque de comportement par défaut** : Le fait de mettre `default y` change le comportement par défaut du noyau. Sur une machine cible (Celeron N4020), cela signifie que par défaut, le scheduler BORE sera actif. Si ce scheduler contient des bugs ou des inefficacités spécifiques à cette architecture, elles seront activées par défaut.
  - **Impact sur la rétrocompatibilité** : Les utilisateurs qui dépendaient du comportement par défaut du scheduler CFS (Completely Fair Scheduler) sans BORE verront leur comportement de planification changer.

### Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
- **Impact potentiellement positif** : Le Celeron N4020 est un processeur faible puissance (6W, 2 cœurs). La priorité donnée aux tâches interactives (bureau, navigation) peut améliorer la sensation de fluidité pour l'utilisateur, surtout si des tâches de fond (mises à jour, indexation) tournent en parallèle.
- **Risque de surcharge** : Le scheduler BORE introduit une logique de calcul supplémentaire (mesure du "burst time", discrimination). Sur un processeur aussi limité, cette surcharge de calcul doit être minimale. Si l'implémentation est lourde, elle pourrait consommer une part significative des cycles CPU disponibles, réduisant les performances globales.
- **Mémoire L2 (4 Mo)** : Comme il n'y a pas de modification de structure de données ici, l'impact sur la mémoire L2 est nul à ce stade. Cependant, le code compilé conditionnellement occupera de l'espace dans le binaire du noyau.

### Ce qui reste NON VERIFIE
- **NON VERIFIE** : L'implémentation réelle du scheduler BORE dans les fichiers `kernel/sched/` (ex: `sched_bore.c` ou modifications de `sched_fair.c`).
- **NON VERIFIE** : L'impact précis de la logique de "burst time" sur la latence et le throughput du Celeron N4020.
- **NON VERIFIE** : Si d'autres fichiers Kconfig ou Makefile sont modifiés pour lier cette option aux fichiers sources correspondants.
- **NON VERIFIE** : Les tests de performance et de stabilité spécifiques à cette configuration matérielle.

---

## Conclusion
Ce diff est une étape de configuration standard qui active par défaut une fonctionnalité de scheduler alternative. Bien que la configuration elle-même soit simple, son activation par défaut (`default y`) a des implications importantes pour le comportement du noyau sur la cible. L'impact réel dépend entièrement de l'implémentation du code C associé, qui n'est pas visible dans ce diff.

---

# kernel/Kconfig.hz

# Analyse du diff : `kernel/Kconfig.hz`

## Contexte
Ce patch introduit une nouvelle option de configuration (`Kconfig`) pour le scheduler **BORE** (Burst-Oriented Response Enhancer). Il ne modifie pas le code C directement, mais définit une constante par défaut utilisée par le scheduler.

---

## Hunk 1 : Ajout de `config MIN_BASE_SLICE_NS`

### Ce que fait le code
Le code ajoute une nouvelle entrée dans le fichier de configuration du noyau (`Kconfig.hz`).
- **Nom de la config** : `MIN_BASE_SLICE_NS`
- **Type** : `int` (entier)
- **Valeur par défaut** : `2000000` (nanosecondes, soit 2 ms).
- **Description** : Explique que le scheduler BORE calcule automatiquement la "base slice" (tranche de temps d'exécution de base) basée sur la fréquence du noyau (`HZ`) et cette valeur minimale.
- **Équation mentionnée** :
  ```
  base_slice_ns = (1000000000 / HZ) * DIV_ROUNDUP(min_base_slice_ns, (1000000000 / HZ))
  ```
  Cela signifie que la tranche de base est un multiple de la période de tick (`1/HZ`), arrondi à la hausse pour être supérieur ou égal à `min_base_slice_ns`.

### Variables et structures touchées
- **Structure `kernel_config`** (ou équivalent dans BORE) : Cette valeur sera probablement lue lors de l'initialisation du scheduler pour définir la limite inférieure de la tranche de temps.
- **Constante `HZ`** : La fréquence du tick système (généralement 100, 250, 300 ou 1000 Hz).
- **Macro `DIV_ROUNDUP`** : Utilisée dans la formule pour l'alignement sur les ticks.

### Risques de régression
- **Nuls pour le noyau de base** : Puisqu'il s'agit uniquement d'une option de configuration (`Kconfig`), elle n'affecte pas le comportement par défaut du noyau standard (qui n'utilise pas BORE).
- **Risque pour les utilisateurs de BORE** : Si la valeur par défaut de 2 ms est trop élevée pour certaines charges de travail réactives, cela peut augmenter la latence perçue. Cependant, la documentation avertit explicitement de ce risque.

### Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
- **Impact positif potentiel** : Le Celeron N4020 est un processeur faible puissance (6 W). Une tranche de temps trop petite (ex: < 1 ms) entraînerait un nombre élevé de changements de contexte (context switches), ce qui est coûteux en cycles CPU et en énergie. Fixer une limite minimale de 2 ms peut aider à réduire la surcharge de planification (scheduling overhead) sur une machine aussi limitée.
- **Impact négatif potentiel** : Si l'utilisateur a des applications très sensibles à la latence (ex: audio en temps réel), 2 ms peut sembler long. Cependant, pour un usage bureautique général sur ce matériel, c'est probablement un bon compromis.
- **Calcul concret** :
  - Si `HZ = 100` (période 10 ms) : `base_slice_ns` sera un multiple de 10 ms >= 2 ms → 10 ms.
  - Si `HZ = 1000` (période 1 ms) : `base_slice_ns` sera un multiple de 1 ms >= 2 ms → 2 ms.
  - Sur un N4020, `HZ` est souvent laissé à 100 ou 250 par défaut pour économiser l'énergie. Avec `HZ=100`, la tranche minimale effective sera de 10 ms, ce qui est raisonnable pour éviter le thrashing.

### Ce qui reste NON VERIFIE
- **NON VERIFIE** : L'implémentation réelle de la formule dans le code C du scheduler BORE. Le diff ne montre que la configuration, pas la logique qui utilise `MIN_BASE_SLICE_NS`.
- **NON VERIFIE** : L'impact réel sur la latence et le throughput avec cette valeur par défaut de 2 ms sur le matériel spécifique (Celeron N4020).
- **NON VERIFIE** : Si cette option est correctement exposée dans `menuconfig` ou `defconfig` pour les architectures x86.
- **NON VERIFIE** : Si la valeur par défaut de 2 000 000 ns (2 ms) est adaptée à toutes les valeurs de `HZ` supportées. Par exemple, si `HZ` est très élevé (ex: 10000 Hz pour le temps réel), 2 ms pourrait être une tranche énorme (20 ticks), ce qui pourrait être contre-productif.

---

# kernel/exit.c

Voici l'analyse détaillée du diff fourni pour le fichier `kernel/exit.c`, dans le contexte du patch BORE (Better OS-oriented Reactivity for Linux) sur un processeur Celeron N4020 (architecture Atom, 2 cœurs, faible puissance de calcul, priorité à la réactivité et à l'efficacité énergétique).

### Contexte Général
Le fichier `kernel/exit.c` gère la fin de vie d'un processus. La fonction `__unhash_process` nettoie les structures de données liées au processus (`task_struct`) lors de son arrêt. Le code manipule les listes chaînées (RCU) qui relient les tâches entre elles.

---

### Hunk 1 : Gestion de la liste `sibling`

```diff
@@ -146,7 +146,11 @@ static void __unhash_process(struct release_task_post *post, struct task_struct
 		detach_pid(post->pids, p, PIDTYPE_SID);
 
 		list_del_rcu(&p->tasks);
+#ifdef CONFIG_SCHED_BORE
+		list_del_rcu(&p->sibling);
+#else /* !CONFIG_SCHED_BORE */
 		list_del_init(&p->sibling);
+#endif /* CONFIG_SCHED_BORE */
 		__this_cpu_dec(process_counts);
 	}
 	list_del_rcu(&p->thread_node);
```

#### 1. Ce que fait le code
Ce bloc modifie la manière dont la tâche (`p`) est retirée de la liste de ses frères/sœurs (`sibling`).
*   **Sans BORE (`!CONFIG_SCHED_BORE`)** : La fonction `list_del_init(&p->sibling)` est appelée. Cette fonction retire l'élément de la liste et réinitialise les pointeurs `prev` et `next` de l'élément à lui-même. C'est une opération "propre" qui prépare la structure pour une réutilisation future ou une destruction immédiate sans risque de corruption de liste.
*   **Avec BORE (`CONFIG_SCHED_BORE`)** : La fonction `list_del_rcu(&p->sibling)` est appelée. Cette fonction retire l'élément de la liste de manière RCU (Read-Copy-Update), mais **ne réinitialise pas** les pointeurs `prev` et `next` de l'élément. Elle laisse les pointeurs pointant vers les anciens voisins.

#### 2. Variables et structures touchées
*   `p` : Pointeur vers la structure `task_struct` du processus en cours de destruction.
*   `p->sibling` : Élément de liste (`struct list_head`) dans la liste des frères/sœurs de la tâche.
*   `CONFIG_SCHED_BORE` : Macro de configuration du noyau.

#### 3. Risques de régression
*   **Risque de corruption mémoire (Dangling Pointers)** : L'utilisation de `list_del_rcu` au lieu de `list_del_init` laisse les pointeurs `prev` et `next` de `p->sibling` inchangés. Si du code ultérieur dans le cycle de vie de la tâche (ou dans un autre contexte) tente d'accéder à `p->sibling` en supposant qu'elle est "init" (c'est-à-dire isolée), cela pourrait mener à une traversée de liste corrompue.
*   **Sécurité RCU** : `list_del_rcu` est sûr pour les lecteurs RCU, mais il faut s'assurer qu'aucun lecteur ne traverse la liste `sibling` *après* que la tâche a été retirée mais *avant* que la grace period RCU ne soit écoulée. Cependant, comme la tâche est en cours de destruction (`exit`), il est peu probable que d'autres tâches essaient de traverser la liste des frères de cette tâche spécifique après son départ, sauf si la synchronisation n'est pas parfaite.
*   **Incohérence de comportement** : Le code introduit une divergence de comportement selon la configuration. Si un bug existe dans la logique RCU de BORE, il ne sera visible qu'avec cette configuration.

#### 4. Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
*   **Performance (Latence d'exit)** : `list_del_rcu` est généralement légèrement plus rapide que `list_del_init` car elle évite l'écriture des pointeurs à eux-mêmes. Sur un processeur faible comme le N4020, cette micro-optimisation est négligeable, mais elle réduit le nombre d'opérations d'écriture mémoire.
*   **Cache L2 (4 Mo)** : La structure `task_struct` est petite. Le fait de ne pas réinitialiser les pointeurs `prev`/`next` signifie que la ligne de cache contenant `p->sibling` n'est pas modifiée (ou moins modifiée) par rapport à `list_del_init`. Cela peut réduire les invalidations de cache sur les autres cœurs si d'autres cœurs lisent cette structure (peu probable pour une tâche mourante, mais possible si des traceurs ou des outils de monitoring y accèdent).
*   **Synchronisation** : Sur un système 2 cœurs, les opérations RCU sont légères. L'impact sur la latence globale est minimal. L'avantage principal de BORE sur ce matériel est la réactivité des tâches interactives, pas nécessairement la vitesse d'exit.

#### 5. Ce qui reste NON VERIFIE
*   **Sémantique de `list_del_rcu` dans ce contexte précis** : Il n'est pas vérifié dans ce diff si `p` est encore accessible via d'autres listes ou structures après cet appel. Si `p` est réutilisé (recyclé) avant la fin de la grace period RCU, les pointeurs `prev`/`next` corrompus pourraient causer des bugs.
*   **Impact sur les autres sous-systèmes** : Aucun autre code dans ce diff ne montre si des parties du noyau (comme `procfs`, `sysfs`, ou les traceurs) s'attendent à ce que `p->sibling` soit initialisée après la destruction.
*   **Correctitude RCU** : Il n'est pas vérifié si le `synchronize_rcu()` ou la fin de la grace period est correctement géré ailleurs pour cette liste spécifique.
*   **Comportement avec `CONFIG_PREEMPT_RT`** : Si le noyau est patché PREEMPT_RT, les sémantiques RCU peuvent différer. Ce diff ne mentionne pas cette compatibilité.

---

### Conclusion pour le Celeron N4020

Ce changement est une **optimisation spécifique à BORE** qui privilégie la simplicité et la vitesse de suppression RCU au détriment de la réinitialisation propre de la structure. Sur un matériel faible comme le N4020 :

1.  **Avantage potentiel** : Légère réduction de la charge CPU lors de la destruction de nombreux processus (ex: scripts de compilation, lancement de nombreux conteneurs).
2.  **Risque principal** : Si le code BORE ou d'autres sous-systèmes supposent que `p->sibling` est isolée après la destruction, cela peut mener à des bugs subtils de corruption de liste.
3.  **Recommandation** : Sur un système embarqué ou critique avec peu de mémoire, il est crucial de s'assurer que la durée de vie RCU des tâches détruites est courte et bien gérée. Le fait de ne pas initialiser les pointeurs augmente le risque que des pointeurs pendantes soient suivies accidentellement.

**Verdict** : Le code semble cohérent avec une stratégie BORE qui minimise les opérations de synchronisation lourdes. Cependant, le risque de régression lié aux pointeurs pendantes (`dangling pointers`) doit être testé rigoureusement, surtout si le système utilise des outils de débogage qui inspectent les structures `task_struct` après leur destruction.

---

# kernel/fork.c

Voici l'analyse détaillée du diff pour le fichier `kernel/fork.c`, dans le contexte d'un noyau Linux patché avec le scheduler **BORE** (Burst-Oriented Response Enhancer), ciblant un processeur **Celeron N4020** (architecture Goldmont, 2 cœurs, 4 Mo L2, TDP 6W).

### Contexte Matériel : Celeron N4020
*   **Architecture :** Goldmont (14nm). Cœur faible en IPC par rapport aux architectures modernes.
*   **Cache L2 :** 4 Mo partagé. C'est un cache modeste. La localité des données (data locality) est critique.
*   **Cœurs :** 2. La contention sur les ressources (cache, bande passante mémoire, locks du noyau) est élevée si plusieurs processus tournent simultanément.
*   **Impact BORE :** Bore vise à réduire la latence perçue et à améliorer la réactivité des tâches interactives. Sur un petit cache L2, la gestion de la "préférence de cache" (cache prefetching/pinning) et la réduction des migrations inutiles sont cruciales pour éviter les *cache misses* coûteux.

---

### Hunk 1 : Inclusion de l'en-tête BORE

```diff
+#ifdef CONFIG_SCHED_BORE
+#include <linux/sched/bore.h>
+#endif /* CONFIG_SCHED_BORE */
```

*   **Ce que fait le code :** Ajoute l'inclusion conditionnelle de l'en-tête spécifique au scheduler BORE (`linux/sched/bore.h`). Cela expose les prototypes des fonctions BORE (comme `task_fork_bore`) au compilateur.
*   **Variables/Structures touchées :** Aucune variable globale. Dépend de la configuration `CONFIG_SCHED_BORE`.
*   **Risques de régression :** Nuls. C'est une inclusion standard conditionnelle.
*   **Effet sur Celeron N4020 :** Négligeable. Cela permet simplement au compilateur de connaître les interfaces BORE.
*   **NON VERIFIE :** La présence effective du fichier `linux/sched/bore.h` dans l'arborescence source n'est pas visible ici, mais est supposée par le patch.

---

### Hunk 2 : Initialisation de la tâche lors du fork

```diff
+#ifdef CONFIG_SCHED_BORE
+	if (likely(p->pid))
+		task_fork_bore(p, current, clone_flags, p->start_time);
+#endif /* CONFIG_SCHED_BORE */
```

*   **Ce que fait le code :**
    *   Appelle la fonction `task_fork_bore` pour la nouvelle tâche `p`.
    *   `current` est le processus père.
    *   `clone_flags` indique le type de fork (ex: `CLONE_THREAD`, `CLONE_VM`, etc.).
    *   `p->start_time` est l'horodatage de création.
    *   La condition `likely(p->pid)` vérifie que la tâche a bien reçu un PID. C'est une optimisation de branchement.
    *   Cette fonction initialise probablement les états internes de BORE pour la nouvelle tâche : préférences de cache, poids de priorité dynamique, et éventuellement la liaison initiale au CPU.

*   **Variables/Structures touchées :**
    *   `task_struct *p` : La nouvelle tâche.
    *   `task_struct *current` : Le processus père.
    *   `clone_flags` : Drapeaux de création.
    *   `p->start_time` : Temps de démarrage.
    *   Structures internes de BORE (non visibles dans ce diff, mais probablement dans `task_struct` via des champs ajoutés par le patch BORE, ex: `bore_state`, `cache_prefetch`, etc.).

*   **Risques de régression :**
    *   **Surcharge CPU :** L'appel à `task_fork_bore` ajoute une surcharge au processus de création de tâche. Sur un Celeron N4020, chaque cycle compte. Si cette fonction est lourde (boucles, allocations mémoire, locks), elle ralentira le fork.
    *   **Cohérence des données :** Si `task_fork_bore` modifie des états de cache ou de priorité, il faut s'assurer qu'aucune course n'existe avec le scheduler principal avant que la tâche ne soit mise en file d'attente.

*   **Effet sur Celeron N4020 :**
    *   **Positif :** Si Bore initialise correctement les préférences de cache pour la nouvelle tâche, elle peut bénéficier du cache L2 déjà chargé par le père (si `CLONE_VM` ou `CLONE_THREAD` est utilisé), réduisant les *cache misses*.
    *   **Négatif potentiel :** Si l'initialisation force une migration immédiate ou une réévaluation de priorité trop agressive, cela peut perturber l'équilibre des 2 cœurs. Le N4020 ayant peu de cœurs, la migration d'un processus d'un cœur à l'autre est coûteuse (invalidation du cache L1/L2 local). Bore doit éviter les migrations inutiles.

*   **NON VERIFIE :**
    *   L'implémentation réelle de `task_fork_bore` (dans `kernel/sched/bore.c` ou similaire).
    *   Le coût exact de l'appel (nombre de cycles).
    *   La manière dont Bore gère la "préférence de cache" initiale.

---

### Hunk 3 : Ajout de la tâche à la liste des frères/sœurs

```diff
+#ifdef CONFIG_SCHED_BORE
+			list_add_tail_rcu(&p->sibling, &p->real_parent->children);
+#else /* !CONFIG_SCHED_BORE */
 			list_add_tail(&p->sibling, &p->real_parent->children);
+#endif /* CONFIG_SCHED_BORE */
```

*   **Ce que fait le code :**
    *   Modifie la manière dont la nouvelle tâche `p` est ajoutée à la liste des enfants de son père (`p->real_parent->children`).
    *   **Version BORE :** Utilise `list_add_tail_rcu`. C'est une opération de liste doublement liée avec protection RCU (Read-Copy-Update).
    *   **Version Standard :** Utilise `list_add_tail` (avec lock de la liste, généralement `tasklist_lock` ou `siglock`).

*   **Variables/Structures touchées :**
    *   `p->sibling` : Élément de liste de la tâche.
    *   `p->real_parent->children` : Liste des enfants.
    *   Verrous de protection de la liste (implicitement gérés par `list_add_tail_rcu` vs `list_add_tail`).

*   **Risques de régression :**
    *   **Complexité RCU :** `list_add_tail_rcu` est plus complexe que `list_add_tail`. Elle nécessite que le lecteur de la liste utilise `list_for_each_entry_rcu` et que les writers attendent les quiescent states si nécessaire (bien que `list_add_tail_rcu` soit souvent sûr sans lock explicite si le lecteur est aussi RCU-safe).
    *   **Incohérence de lecture :** Si le code qui parcourt la liste `children` n'est pas adapté à RCU (c'est-à-dire s'il utilise `list_for_each_entry` au lieu de `list_for_each_entry_rcu`), cela peut entraîner des lectures corrompues ou des crashes.
    *   **Performance :** `list_add_tail_rcu` peut être légèrement plus lent que `list_add_tail` sur des architectures sans lock-free optimal, mais sur x86, c'est généralement très rapide. Cependant, il faut vérifier que tous les parcours de la liste `children` sont bien protégés par RCU.

*   **Effet sur Celeron N4020 :**
    *   **Positif :** Réduction de la contention sur les locks. Sur un système à 2 cœurs, si plusieurs threads créent des processus simultan

---

# kernel/futex/waitwake.c

Voici l'analyse détaillée du diff pour le fichier `kernel/futex/waitwake.c`, dans le contexte d'un processeur Celeron N4020 (architecture Atom, 2 cœurs, faible puissance de calcul, priorité à l'efficacité énergétique et à la latence faible pour les tâches interactives) avec le scheduler BORE.

### Contexte Général
Le fichier `kernel/futex/waitwake.c` gère les primitives de synchronisation Futex (Fast Userspace Mutex). La fonction `futex_do_wait` est critique car elle est appelée très fréquemment lors de l'attente de verrous. Sur un système embarqué ou faible puissance comme le N4020, la surcharge (overhead) de ces appels système et de la mise en veille/réveil des tâches est significative.

---

### Hunk 1 : Inclusions conditionnelles

```diff
@@ -4,6 +4,9 @@
 #include <linux/sched/task.h>
 #include <linux/sched/signal.h>
 #include <linux/freezer.h>
+#ifdef CONFIG_SCHED_BORE
+#include <linux/sched/bore.h>
+#endif /* CONFIG_SCHED_BORE */
 
 #include "futex.h"
```

#### 1. Ce que fait le code
Ce bloc ajoute une inclusion conditionnelle de l'en-tête `<linux/sched/bore.h>` uniquement si la configuration du noyau `CONFIG_SCHED_BORE` est activée. Cela permet au fichier de connaître la structure `bore` associée à la tâche courante (`current`).

#### 2. Variables et structures touchées
*   **Structure `task_struct`** : Implicitement, via l'en-tête `bore.h`, qui définit probablement le champ `bore` au sein de `task_struct`.
*   **Champ `bore.futex_waiting`** : Supposé être un booléen ou un champ d'état dans la structure BORE.

#### 3. Risques de régression
*   **Nuls** : C'est une inclusion standard conditionnelle. Aucun risque de régression fonctionnelle.
*   **Compilation** : Si `CONFIG_SCHED_BORE` n'est pas défini, le code ne compile pas si on essaie d'accéder à `current->bore` sans cette inclusion. Ici, l'inclusion est correctement protégée par `#ifdef`.

#### 4. Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
*   **Impact mémoire** : Négligeable. L'en-tête est inclus au moment de la compilation, pas à l'exécution.
*   **Performance** : Aucun impact direct.

#### 5. NON VERIFIE
*   La structure exacte de `struct bore` dans `linux/sched/bore.h` n'est pas visible ici. On suppose qu'elle contient un champ `futex_waiting`.

---

### Hunk 2 : Marquage de l'attente Futex

```diff
@@ -384,7 +387,15 @@ void futex_do_wait(struct futex_q *q, struct hrtimer_sleeper *timeout)
 		 * is no timeout, or if it has yet to expire.
 		 */
 		if (!timeout || timeout->task)
+#ifdef CONFIG_SCHED_BORE
+		{
+			current->bore.futex_waiting = true;
+#endif /* CONFIG_SCHED_BORE */
 			schedule();
+#ifdef CONFIG_SCHED_BORE
+			current->bore.futex_waiting = false;
+		}
+#endif /* CONFIG_SCHED_BORE */
 	}
 	__set_current_state(TASK_RUNNING);
 }
```

#### 1. Ce que fait le code
Ce bloc entoure l'appel à `schedule()` (qui met la tâche actuelle en sommeil) avec la mise à jour d'un indicateur dans la structure BORE de la tâche courante (`current`).
*   **Avant `schedule()`** : `current->bore.futex_waiting` est mis à `true`.
*   **Après `schedule()`** : `current->bore.futex_waiting` est remis à `false`.

L'objectif est d'informer le scheduler BORE que la tâche est actuellement en attente d'un événement Futex (verrou, condition variable, etc.). Cela permet au scheduler de prendre des décisions d'ordonnancement spécifiques pour les tâches en attente de synchronisation.

#### 2. Variables et structures touchées
*   **`current`** : Pointeur vers la `task_struct` de la tâche en cours d'exécution.
*   **`current->bore`** : Structure de données spécifique à BORE attachée à la tâche.
*   **`current->bore.futex_waiting`** : Champ booléen indiquant l'état d'attente Futex.
*   **`schedule()`** : Fonction du noyau qui déclenche le changement de contexte.

#### 3. Risques de régression
*   **Atome de la mise à jour** : L'écriture de `current->bore.futex_waiting` n'est pas explicitement protégée par un verrou ou une opération atomique dans ce snippet. Cependant, comme cela se fait dans le contexte de la tâche courante juste avant de dormir, et que la tâche est seule à modifier son propre état avant de se mettre en sommeil, cela est généralement sûr.
*   **Risque de race condition** : Si un autre CPU ou une interruption modifie `current->bore` pendant que cette tâche est en sommeil, il n'y a pas de conflit car la tâche ne lit pas ce champ pendant son sommeil. Le réveil se fait via la structure `futex_q`, pas via la lecture de `futex_waiting`.
*   **Sémantique BORE** : Le risque principal est que BORE utilise ce champ pour prendre des décisions de priorité ou de placement. Si la logique BORE suppose que ce champ est toujours cohérent avec l'état réel de la tâche, une erreur de mise à jour (oubli de remise à false) pourrait fausser les statistiques ou les priorités. Ici, la remise à false est bien effectuée après `schedule()`.

#### 4. Effet sur une machine 2 cœurs / 4 Mo L2 (Celeron N4020)
*   **Latence de réveil** : En marquant explicitement l'attente Futex, BORE peut potentiellement optimiser le réveil de la tâche. Sur un processeur faible, éviter les réveils inutiles ou optimiser le placement sur les 2 cœurs disponibles est crucial.
*   **Surcharge CPU** : L'ajout de deux écritures mémoire (booléennes) autour de `schedule()` est extrêmement léger. Sur un N4020, chaque cycle compte, mais cette surcharge est négligeable par rapport au coût de `schedule()` lui-même (changement de contexte, sauvegarde/restauration des registres, gestion de la file d'attente).
*   **Efficacité énergétique** : Si BORE utilise cette information pour mieux prédire les périodes d'inactivité, cela pourrait aider à entrer plus rapidement dans des états de faible consommation (C-states), bénéfique pour un appareil à 6W.

#### 5. NON VERIFIE
*   **Implémentation de `schedule()` dans BORE** : On ne voit pas si `schedule()` est modifié pour vérifier `futex_waiting`. L'effet réel dépend entièrement de la logique interne de BORE qui n'est pas dans ce diff.
*   **Synchronisation mémoire** : On ne voit pas si des barrières de mémoire (`smp_wmb`, etc.) sont nécessaires autour de l'écriture de `futex_waiting`. Sur une architecture x86 (Celeron N4020), les barrières explicites sont souvent moins critiques pour la cohérence simple, mais la sémantique du scheduler doit être vérifiée.
*   **Impact sur les tâches en temps réel** : Si BORE modifie les priorités des tâches en attente Futex, cela peut affecter les tâches temps réel. Ce point n'est pas visible.
*   **Concurrence sur `current->

---

# kernel/sched/Makefile

### Analyse du diff : `kernel/sched/Makefile`

Ce diff modifie le fichier de construction (`Makefile`) du sous-système de planification (scheduler) du noyau Linux. Il s'agit d'une modification de configuration standard pour inclure une nouvelle source.

#### Hunk 1 : Ajout de `bore.o`

```diff
@@ -40,3 +40,4 @@ obj-y += core.o
 obj-y += fair.o
 obj-y += build_policy.o
 obj-y += build_utility.o
+obj-$(CONFIG_SCHED_BORE) += bore.o
```

**Ce que fait le code :**
*   Le patch ajoute une ligne à la fin du fichier `Makefile`.
*   Cette ligne définit une règle de compilation conditionnelle : `obj-$(CONFIG_SCHED_BORE) += bore.o`.
*   Cela signifie que le fichier source `bore.c` (qui sera compilé en objet `bore.o`) ne sera inclus dans le noyau que si la configuration du noyau (`Kconfig`) active l'option `CONFIG_SCHED_BORE`.
*   C'est la méthode standard pour ajouter un nouveau module ou objet dans le noyau Linux de manière configurable.

**Variables et structures touchées :**
*   `CONFIG_SCHED_BORE` : Variable de configuration booléenne (ou trisate) définie dans les fichiers `Kconfig` associés.
*   `obj-$(...)` : Syntaxe Makefile standard pour les dépendances conditionnelles.
*   `bore.o` : L'objet cible résultant de la compilation de `bore.c`.

**Risques de régression :**
*   **Nuls** pour la compilation elle-même. C'est une opération mécanique et sûre.
*   **Risque indirect** : Si le fichier `bore.c` n'existe pas, ou s'il contient des erreurs de compilation, le build échouera. Cependant, le diff suppose que le fichier source existe déjà dans l'arbre de code.
*   Aucun impact sur les performances ou le comportement du scheduler tant que `CONFIG_SCHED_BORE` n'est pas activé.

**Effet sur une machine Celeron N4020 (2 cœurs, 4 Mo L2, 6 W) :**
*   **Si `CONFIG_SCHED_BORE` est désactivé (par défaut ou non sélectionné) :** Aucun impact. Le fichier `bore.c` n'est pas compilé, ni inclus dans le noyau. La consommation de mémoire et de CPU reste inchangée.
*   **Si `CONFIG_SCHED_BORE` est activé :**
    *   **Mémoire :** L'ajout de `bore.o` augmente légèrement la taille du noyau en mémoire (quelques kilo-octets, selon la taille de `bore.c`). Sur une machine avec 4 Mo de cache L2, cela est négligeable.
    *   **CPU :** L'activation de cette option introduira la logique de planification BORE. L'impact réel dépend de l'implémentation de `bore.c` (qui n'est pas visible ici). Pour un Celeron N4020 (architecture Atom, faible puissance), il faut s'assurer que la surcharge de calcul du scheduler BORE est minimale pour ne pas pénaliser les tâches légères.

**Ce qui reste NON VERIFIE :**
*   L'existence et le contenu du fichier `bore.c` : Le diff ne montre pas le code source de `bore.c`. On ne peut pas vérifier si le code est correct, optimisé ou s'il contient des bugs.
*   La définition de `CONFIG_SCHED_BORE` dans les fichiers `Kconfig` : On suppose que cette option existe et est correctement définie.
*   L'impact fonctionnel de l'activation de `CONFIG_SCHED_BORE` : Sans voir le code de `bore.c`, on ne peut pas évaluer si le scheduler BORE est adapté à une architecture 2 cœurs à faible consommation.

---

# kernel/sched/bore.c



---

# kernel/sched/build_utility.c



---

# kernel/sched/core.c

Voici l'analyse détaillée du patch BORE sur `kernel/sched/core.c`, hunk par hunk.

---

### Hunk 1 : Inclusion des en-têtes BORE

```diff
@@ -99,6 +99,10 @@
 #include "../smpboot.h"


---

# kernel/sched/debug.c

Voici l'analyse détaillée du diff pour le fichier `kernel/sched/debug.c`, dans le contexte d'un processeur Celeron N4020 (architecture Atom, 2 cœurs, faible puissance de calcul, priorité à l'efficacité énergétique et à la latence interactive).

### Contexte Général
Ce patch introduit ou modifie les points de contrôle (debugfs/sysctl) pour la fonctionnalité **BORE** (Better O(1) Reordering Engine ou similaire, selon l'implémentation spécifique du scheduler BORE). Il ajoute un nouveau paramètre `min_base_slice` et expose la `bore_score` des tâches.

---

### Hunk 1 : Définition de la macro `DEFINE_SYSCTL_SCHED_FUNC` et de `min_base_slice`

```diff
+#ifdef CONFIG_SCHED_BORE
+#define DEFINE_SYSCTL_SCHED_FUNC(name, update_func) \
+static ssize_t sched_##name##_write(struct file *filp, const char __user *ubuf, size_t cnt, loff_t *ppos) \
+{ \
+	char buf[16]; \
+	unsigned int value; \
+\
+	if (cnt > 15) \
+		cnt = 15; \
+\
+	if (copy_from_user(&buf, ubuf, cnt)) \
+		return -EFAULT; \
+	buf[cnt] = '\0'; \
+\
+	if (kstrtouint(buf, 10, &value)) \
+		return -EINVAL; \
+\
+	sysctl_sched_##name = value; \
+	sched_update_##update_func(); \
+\
+	*ppos += cnt; \
+	return cnt; \
+} \
...
+DEFINE_SYSCTL_SCHED_FUNC(min_base_slice, min_base_slice)
```

**Ce que fait le code :**
1.  Définit une macro pour générer automatiquement les fonctions `write`, `show` et `open` pour un fichier debugfs/sysctl.
2.  Crée un fichier `min_base_slice` qui permet d'écrire une valeur entière (`unsigned int`) depuis l'espace utilisateur.
3.  La valeur est copiée, convertie, assignée à la variable globale `sysctl_sched_min_base_slice`, puis la fonction de mise à jour `sched_update_min_base_slice()` est appelée.

**Variables et structures touchées :**
*   `sysctl_sched_min_base_slice` : Variable globale (non visible ici, mais implicite).
*   `sched_update_min_base_slice()` : Fonction de mise à jour dynamique.
*   `buf[16]` : Tampon local sur la pile.

**Risques de régression :**
*   **Taille du tampon :** `buf[16]` est suffisant pour un entier 32-bit (max 10 chiffres + null terminator). C'est sûr.
*   **Sécurité utilisateur :** L'utilisation de `copy_from_user` et `kstrtouint` est standard et robuste.
*   **Performance sur Celeron :** L'allocation de `buf[16]` sur la pile est minime. L'opération `kstrtouint` est légère. Aucun risque majeur de latence ici.

**Effet sur Celeron N4020 (2 cœurs, 4 Mo L2) :**
*   **Positif :** Permet d'ajuster finement la tranche de temps minimale (`min_base_slice`). Sur un processeur faible, avoir une tranche minimale bien calibrée peut éviter les changements de contexte trop fréquents pour des tâches très courtes, économisant ainsi de l'énergie.
*   **Neutre :** L'écriture dans ce fichier est une opération rare (configuration).

**NON VERIFIE :**
*   La définition de `sysctl_sched_min_base_slice` et de `sched_update_min_base_slice()` dans d'autres fichiers (`sched.h`, `sched_core.c` ou équivalent).
*   La valeur par défaut de `min_base_slice` et son impact réel sur la planification.

---

### Hunk 2 : Gestion conditionnelle de `sched_scaling`

```diff
+#endif /* CONFIG_SCHED_BORE */
...
+#endif /* CONFIG_SCHED_BORE */
```

**Ce que fait le code :**
*   Ferme la section `#ifdef CONFIG_SCHED_BORE` qui contenait la macro.
*   À la fin du fichier (lignes 256+), il ferme le bloc `#ifdef CONFIG_SCHED_BORE` qui englobait potentiellement d'autres définitions (bien que le diff montre surtout la fermeture après `sched_scaling_fops`).
*   **Important :** Le code montre que si `CONFIG_SCHED_BORE` est activé, la fonction `sched_scaling_write` (et ses fops) ne sont **pas** compilées ou sont masquées. À l'inverse, si BORE est désactivé, `tunable_scaling` est créé.

**Variables et structures touchées :**
*   `sched_scaling_fops` : Structure de fichiers pour le scaling.

**Risques de régression :**
*   **Exclusion mutuelle :** Il semble y avoir une exclusivité entre BORE et `tunable_scaling`. Si un utilisateur s'attend à avoir les deux, cela échouera.
*   **Compatibilité :** Si le système est compilé sans BORE, le comportement reste inchangé (le code `sched_scaling` est présent).

**Effet sur Celeron N4020 :**
*   Si BORE est activé, l'utilisateur ne peut plus utiliser l'interface `tunable_scaling` (si elle existe dans cette version du noyau). Cela simplifie l'interface de configuration pour BORE, évitant les conflits de paramètres.

**NON VERIFIE :**
*   Pourquoi `tunable_scaling` est-il exclu quand BORE est actif ? Est-ce que BORE gère le scaling différemment ?
*   L'impact de la suppression de `sched_scaling` sur les systèmes non-BORE (le diff montre `#endif` après les fops, mais il faut vérifier si `sched_scaling_write` est définie ailleurs ou si ce hunk gère uniquement les fops). *Note : Le diff montre que `sched_scaling_write` est définie juste avant, et le `#endif` la ferme. Donc si BORE est actif, `sched_scaling` n'est pas compilé du tout.*

---

### Hunk 3 : Initialisation de `debugfs` dans `sched_init_debug`

```diff
+#ifdef CONFIG_SCHED_BORE
+	debugfs_create_file("min_base_slice_ns", 0644, debugfs_sched, NULL, &sched_min_base_slice_fops);
+	debugfs_create_u32("base_slice_ns", 0444, debugfs_sched, &sysctl_sched_base_slice);
+#else /* !CONFIG_SCHED_BORE */
 	debugfs_create_u32("base_slice_ns", 0644, debugfs_sched, &sysctl_sched_base_slice);
+#endif /* CONFIG_SCHED_BORE */
```

**Ce que fait le code :**
1.  **Si BORE est actif :**
    *   Crée un fichier `min_base_slice_ns` en lecture/écriture (0644) utilisant les fops définis plus haut.
    *   Crée un fichier `base_slice_ns` en **lecture seule** (0444).
2.  **Si BORE est inactif :**
    *   Crée un fichier `base_slice_ns` en lecture/écriture (0644).

**Variables et structures touchées :**
*   `debugfs_sched` : Répertoire racine des fichiers de debug du scheduler.
*   `sysctl_sched_base_slice` : Variable globale.

**Risques de régression :**
*   **Changement de permissions :** `base_slice_ns` passe de 0644 (RW) à 0444 (R) quand BORE est activé. Cela signifie que l'utilisateur ne peut plus modifier `base_slice_ns` directement via debugfs quand BORE est actif. Il doit peut-être passer par d'autres mécanismes ou c'est géré par BORE.
*   **Risque de confusion

---

# kernel/sched/fair.c

Voici l'audit technique détaillé, hunk par hunk, du patch BORE appliqué à l'ordonnanceur EEVDF (`kernel/sched/fair.c`), évalué sous les contraintes spécifiques d'un processeur Intel Celeron N4020 (Gemini Lake Refresh, microarchitecture Goldmont Plus, 2 cœurs

---

# kernel/sched/sched.h

 : Déclaration d'origine sans `__read_mostly` et avec `unsigned int`.
        *   `+#endif /* CONFIG_SCHED_BORE */`
    *   *Ce que fait le code*:
        *   Expose une nouvelle variable de configuration globale `sysctl_sched_min_base_slice`.

---

# kernel/sched/bore.c

## Fragment 1

Voici l'analyse détaillée du **Fragment 0** du patch BORE, optimisée pour un contexte matériel contraint (Celeron N4020 : 2 cœurs, 4 Mo L2, faible puissance).

### Analyse Ligne par Ligne

#### 1. En-têtes et Dépendances
```c
+#include <linux/cpuset.h>
+#include <linux/sched/task.h>
+#include <linux/sched/bore.h>
+#include "sched.h"
```
*   **Rôle** : Inclusion des structures de base du scheduler et des définitions spécifiques à BORE (`bore.h`).
*   **Risque** : Faible. Standard.
*   **Impact N4020** : Négligeable.

#### 2. Configuration par défaut (`__read_mostly`)
```c
+DEFINE_STATIC_KEY_TRUE(sched_bore_key);
+u8   __read_mostly sched_bore                   = 1;
+u8   __read_mostly sched_burst_inherit_type     = 2;
+u8   __read_mostly sched_burst_protect_slice_lv = 1;
+u8   __read_mostly sched_burst_smoothness       = 1;
+u8   __read_mostly sched_burst_penalty_offset   = 24;
+uint __read_mostly sched_burst_penalty_scale    = 1536;
+uint __read_mostly sched_burst_cache_lifetime   = 75000000;
+
+uint __read_mostly sched_credit_cap_us = 16000;
```
*   **Rôle** : Définition des paramètres globaux du scheduler. `__read_mostly` place ces variables dans une section mémoire optimisée pour la lecture (réduit les invalidations de cache lors des écritures).
*   **Structure/Variable** :
    *   `sched_bore` : Interrupteur global.
    *   `sched_burst_*` : Paramètres de gestion des "bursts" (rafales de CPU).
    *   `sched_credit_cap_us` : Plafond de crédit de temps (16 ms).
*   **Risque de régression** : Moyen. Si les valeurs par défaut sont trop agressives, elles peuvent pénaliser les tâches I/O ou les tâches légères.
*   **Impact N4020 (2 cœurs/4Mo L2)** :
    *   **Positif** : `__read_mostly` est crucial ici. Sur un petit cache L2, éviter les invalidations de cache pour ces variables globales améliore la localité des données.
    *   **Attention** : `sched_burst_cache_lifetime = 75000000` (75 ms). C'est une durée de vie de "cache" de comportement. Sur un système à 2 cœurs, cela permet de maintenir la préférence de placement sur un cœur pour les tâches bursty, réduisant les migrations inutiles (coûteuses en énergie et en cache).

#### 3. Constantes de bornage (`maxval_*`)
```c
+static int __maybe_unused maxval_prio    =   39;
+static int __maybe_unused maxval_6_bits  =   63;
+static int __maybe_unused maxval_8_bits  =  255;
+static int __maybe_unused maxval_12_bits = 4095;
+static int __maybe_unused maxval_16_bits = 65535;
+static int __maybe_unused maxval_1_million = 1000000;
```
*   **Rôle** : Définition de limites statiques pour les calculs de pénalité et de priorité. `__maybe_unused` évite les avertissements du compilateur si certaines ne sont pas utilisées dans tous les chemins de code.
*   **Risque** : Nul.
*   **Impact N4020** : Ces constantes sont en ligne (inline) ou optimisées par le compilateur. Aucun impact mémoire dynamique.

#### 4. Macros de calcul
```c
+#define MAX_BURST_PENALTY ((40U << 8) - 1)
+#define BURST_CACHE_SAMPLE_LIMIT 63
+#define BURST_CACHE_SCAN_LIMIT (BURST_CACHE_SAMPLE_LIMIT * 2)
```
*   **Rôle** : Définition de limites pour les tableaux et les calculs de pénalité.
*   **Impact N4020** : `BURST_CACHE_SAMPLE_LIMIT = 63` suggère un tableau de taille 64. Cela tient facilement dans un seul cache line (64 octets), ce qui est excellent pour la performance sur N4020.

#### 5. Table de lookup réciproque
```c
+static u32 bore_reciprocal_lut[BURST_CACHE_SAMPLE_LIMIT + 1];
```
*   **Rôle** : Table de lookup (LUT) pour accélérer les calculs de division/réciproque.
*   **Risque** : Faible. Initialisation statique.
*   **Impact N4020** : **Critique**. Cette table (64 * 4 = 256 octets) est petite et reste souvent dans le cache L1/L2. Elle évite des instructions de division matérielles lentes sur l'architecture Atom/Celeron.

#### 6. Static Keys (Branch Prediction)
```c
+DEFINE_STATIC_KEY_TRUE(sched_burst_inherit_key);
+DEFINE_STATIC_KEY_TRUE(sched_burst_ancestor_key);
+DEFINE_STATIC_KEY_TRUE (sched_burst_protect_slice_cond_key);
+DEFINE_STATIC_KEY_FALSE(sched_burst_protect_slice_prefer_key);
+DEFINE_STATIC_KEY_FALSE(sched_credit_key);
```
*   **Rôle** : Implémentation de "Static Keys" (jump labels). Permet de désactiver à chaud les branches de code BORE avec un coût de performance quasi nul si désactivées.
*   **Risque** : Faible. Standard dans le noyau moderne.
*   **Impact N4020** : **Très positif**. Sur un processeur à faible fréquence, éviter les branches conditionnelles inutiles (si `sched

---

## Fragment 2

Voici l'analyse du **Fragment 1** du patch BORE, spécifiquement optimisée pour un **Celeron N4020** (2 cœurs, 4 Mo L2, faible puissance de calcul, architecture Atom Goldmont).

### Analyse Ligne par Ligne

#### 1. `effective_prio_bore`
```c
u8 effective_prio_bore(struct task_struct *p) {
	int prio = p->static_prio - MAX_RT_PRIO;
	if (static_branch_likely(&sched_bore_key))
		prio += bore_score(p);
	prio &= ~(prio >> 31);
	s32 diff = prio - maxval_prio;
	prio -= (diff & ~(diff >> 31));
	return (u8)prio;
}
```
*   **Rôle** : Calcule la priorité effective en ajoutant une pénalité BORE à la priorité statique.
*   **Structure/Variable** : `task_struct::static_prio`, `bore_score()` (non défini ici, probablement calculé via `bore_ctx`).
*   **Risque Regression** : **Faible**. La logique de bornage (`prio &= ...` et `prio -= ...`) est une astuce bitwise standard pour `max(0, prio)`.
*   **Effet N4020 (2C/4Mo)** :
    *   `static_branch_likely` est très efficace (branch prediction).
    *   Les opérations bitwise (`>> 31`, `&`, `-`) sont rapides sur Goldmont.
    *   **Attention** : Si `bore_score(p)` est lourd, cela impacte la latence de réveil. Sur 2 cœurs, la contention sur les caches L2 peut augmenter si `bore_score` accède à la mémoire.

#### 2. `update_penalty`
```c
static void update_penalty(struct task_struct *p) {
	struct bore_ctx *ctx = &p->bore;

	u8  prev_prio = effective_prio_bore(p);

	s32 diff = (s32)ctx->curr_penalty - (s32)ctx->prev_penalty;
	u16 max_val = ctx->curr_penalty - (diff & (diff >> 31));
	u32 is_kthread = !!(p->flags & PF_KTHREAD);
	ctx->penalty = max_val & -(s32)(!is_kthread);

	u8 new_prio = effective_prio_bore(p);
	if (new_prio != prev_prio)
		reweight_task_by_prio(p, new_prio);
}
```
*   **Rôle** : Met à jour la pénalité courante (`ctx->penalty`) en prenant le max entre `curr` et `prev`, et applique une logique spéciale pour les kthreads (pénalité à 0).
*   **Structure/Variable** : `bore_ctx::curr_penalty`, `bore_ctx::prev_penalty`, `bore_ctx::penalty`.
*   **Risque Regression** : **Moyen**. L'accès à `p->flags` nécessite un verrou ou une lecture atomique. `reweight_task_by_prio` peut déclencher des rééquilibrages de CFS.
*   **Effet N4020 (2C/4Mo)** :
    *   Calcul simple, peu de cycles.
    *   **Point critique** : `reweight_task_by_prio` peut être coûteux. Sur un système à 2 cœurs, les rééquilibrages fréquents augmentent la contention sur les spinlocks du scheduler.

#### 3. `update_curr_bore`
```c
void update_curr_bore(struct task_struct *p, u64 delta_exec) {
	struct bore_ctx *ctx = &p->bore;
	if (ctx->stop_update) return;

	ctx->burst_time += delta_exec;
	u32 curr_penalty = ctx->curr_penalty = calc_burst_penalty(ctx->burst_time);

	if (curr_penalty <= ctx->prev_penalty) return;
	update_penalty(p);
}
```
*   **Rôle** : Accumule le temps d'exécution (`burst_time`) et calcule la pénalité. Ne met à jour la pénalité effective que si elle augmente.
*   **Structure/Variable** : `bore_ctx::burst_time`, `bore_ctx::curr_penalty`.
*   **Risque Regression** : **Faible**. Ajout simple d'accumulateur.
*   **Effet N4020 (2C/4Mo)** :
    *   `calc_burst_penalty` est **NON VERIFIE**. Si c'est une fonction lourde (ex: division, pow), c'est un goulot d'étranglement majeur sur un N4020.
    *   L'optimisation `if (curr_penalty <= ctx->prev_penalty) return;` est **excellent** pour les 2 cœurs : elle évite les mises à jour inutiles et les rééquilibrages CFS.

#### 4. `restart_burst_bore`
```c
void restart_burst_bore(struct task_struct *p) {
	struct bore_ctx *ctx = &p->bore;
	u32 new_penalty = binary_smooth(ctx->curr_penalty, ctx->prev_penalty);
	ctx->prev_penalty = new_penalty;
	ctx->curr_penalty = 0;
	ctx->burst_time = 0;
	update_penalty(p);
}
```
*   **Rôle** : Réinitialise le burst et lisse la pénalité précédente.
*   **Structure/Variable** : `bore_ctx::prev_penalty`, `bore_ctx::curr_penalty`, `bore_ctx::burst_time`.
*   **Risque Regression** : **Faible**.
*   **Effet N4020 (2C/4Mo)** :
    *   `binary_smooth` est **NON VERIFIE**. S'il utilise des multiplications 64-bit, cela peut être lent sur Goldmont (ALU 32-bit optimisé).
    *   Appel à `update_penalty` qui peut déclencher `reweight_task_by_prio`.

#### 5. `restart_burst_rescale_deadline_bore`
```c
void restart_burst_rescale_deadline_bore(struct task_struct *p) {

---

## Fragment 3

Voici l'analyse détaillée du fragment 2 du patch BORE, optimisée pour un contexte **Celeron N4020 (2 cœurs, 4 Mo L2, 6 W)**.

### 1. `inherit_from_ancestor_hub`
**Rôle :** Calcule la pénalité à hériter en remontant la hiérarchie des processus (arbre des tâches) jusqu'à un "hub" (parent commun ou thread leader). Utilise un cache (`burst_cache`) pour éviter de recalculer à chaque fork.

*   **Lignes clés :**
    *   `rcu_dereference(ancestor->real_parent)` : Navigation RCU-safe dans l'arbre des tâches.
    *   `count_children_upto2(ancestor) <= sole_child_count` : Condition de boucle pour identifier les branches simples (chaînes de fork) vs les hubs (forks multiples).
    *   `for_each_child_task` : Boucle sur les enfants directs pour agréger la pénalité (`total += descendant->bore.penalty`).
    *   `burst_cache_expired` / `update_burst_cache` : Mécanisme de mise en cache pour éviter la surcharge de calcul lors de forks fréquents.

*   **Risque de régression :**
    *   **Haute complexité temporelle dans le pire des cas :** La boucle `for_each_child_task` peut être coûteuse si un processus père a beaucoup d'enfants. Bien que limité par `BURST_CACHE_SCAN_LIMIT`, cela reste une opération O(N) dans la profondeur/branche.
    *   **RCU Overhead :** L'usage intensif de `rcu_dereference` et de la traversée d'arbre peut augmenter la latence d'interrompement ou de fork sur un CPU faible.

*   **Effet sur Celeron N4020 (2 cœurs, 4 Mo L2) :**
    *   **Négatif (Cache L2) :** La structure `bore_bc` et les pointeurs traversés peuvent causer des *cache misses* L2 si l'arbre des tâches est profond ou large. Avec seulement 4 Mo de L2, la localité des données est critique.
    *   **Négatif (CPU 2 cœurs) :** Si un fork se produit sur un cœur occupé par une tâche CPU-intensive, le calcul de l'héritage ajoute une latence non négligeable. Le "hub detection" est plus complexe que sur un scheduler simple.

### 2. `inherit_from_thread_group`
**Rôle :** Calcule la pénalité à hériter des threads frères (même `group_leader`). Utilise aussi un cache (`bc`) spécifique au groupe.

*   **Lignes clés :**
    *   `for_each_thread(leader, sibling)` : Itération sur les threads du même groupe.
    *   `task_is_bore_eligible` : Filtre les threads non éligibles.
    *   `update_burst_cache` : Met à jour le cache de pénalité du groupe.

*   **Risque de régression :**
    *   **Faible.** La boucle est limitée par `BURST_CACHE_SAMPLE_LIMIT`.
    *   **Risque de cohérence :** Si les pénalités des threads changent rapidement, le cache peut devenir obsolète, mais le mécanisme d'expiration (`burst_cache_expired`) gère cela.

*   **Effet sur Celeron N4020 :**
    *   **Neutre/Positif.** Les threads partagent souvent la même mémoire et les mêmes structures. Le cache `bc` profite de la localité. Sur 2 cœurs, la synchronisation entre threads frères est moins critique que sur un grand serveur, mais le calcul reste léger.

### 3. `task_fork_bore`
**Rôle :** Point d'entrée principal lors du fork/clonage. Détermine le type d'héritage et met à jour le contexte BORE de la nouvelle tâche.

*   **Lignes clés :**
    *   `static_branch_likely(&sched_bore_key)` : Vérification rapide si BORE est actif.
    *   `rcu_read_lock()` / `rcu_read_unlock()` : Protège la lecture de la structure `p->bore` et des parents.
    *   `inherit_from_thread_group` vs `inherit_from_ancestor_hub` : Choix dynamique selon les flags de clone et la configuration (`sched_burst_inherit_type`).
    *   `ctx->prev_penalty = inherited_penalty` : Héritage de la pénalité.
    *   `update_penalty(p)` : Recalcule la pénalité courante basée sur l'héritage.

*   **Risque de régression :**
    *   **Critique : Surcharge de fork.** Le fork est une opération critique pour la réactivité. Ajouter RCU locks, des appels de fonction complexes (`inherit_from_...`) et des mises à jour de pénalité augmente significativement le temps de fork.
    *   **Risque de latence :** Sur un système embarqué à faible puissance, un fork lourd peut bloquer le scheduler plus longtemps que nécessaire.

*   **Effet sur Celeron N4020 :**
    *   **Négatif (Latence de fork) :** Avec seulement 2 cœurs, chaque cycle perdu dans `task_fork_bore` impacte directement la réactivité globale. L'ajout de `rcu_read_lock` et de calculs de pénalité peut rendre les forks perceptiblement plus lents, surtout si les caches L2 sont saturés.
    *   **Négatif (Consommation énergétique) :** Plus de calculs = plus d'activité CPU = potentiellement plus de cycles à haute fréquence (si le CPU booste) ou plus de temps à rester actif, ce qui va à l'encontre de l'objectif 6W.

### 4. `reset_task_bore`
**Rôle :** Réinitialise le contexte BORE d'une tâche lors de son arrêt ou de sa réinitialisation.

*   **Lignes clés :**
    *   `memset(&p->bore, 0, sizeof(struct bore_ctx))` : Effacement simple.

*   **Risque de régression :** **Très faible.** Opération standard et rapide.

*   **Effet sur Celeron N4020 :** **Neutre.** `memset` est optim

---

## Fragment 4

Voici l'analyse du fragment 3 du patch BORE, structurée par blocs logiques et adaptée à une architecture Celeron N4020 (2 cœurs, 4 Mo L2, faible puissance).

### 1. Initialisation et Pré-calcul (Lignes `+printk` à `+reset_task_bore`)

*   **Rôle** : Journalisation du chargement, pré-calcul d'une table d'inverse réciproque (`bore_reciprocal_lut`) pour accélérer les divisions, et initialisation de la tâche init (`init_task`).
*   **Structure/Variable** : `bore_reciprocal_lut` (LUT globale), `init_task`.
*   **Risque de régression** : **Faible**. L'initialisation de `init_task` est critique. Si `reset_task_bore` échoue ou corrompt les états de base, le scheduler peut bloquer le démarrage.
*   **Effet 2 cœurs/4 Mo L2** :
    *   **LUT** : Le pré-calcul se fait une seule fois au boot. Coût CPU négligeable.
    *   **Mémoire** : La LUT occupe une mémoire statique. Sur 4 Mo L2, l'impact est minime, mais la localité des données est bonne (données statiques).
    *   **Performance** : L'utilisation de `div64_u64` dans une boucle au boot est acceptable (non critique pour la latence temps réel).

### 2. Réajustement des poids (`readjust_all_task_weights`)

*   **Rôle** : Parcourt tous les processus existants et met à jour leurs poids de priorité BORE.
*   **Structure/Variable** : `task_struct`, `rq` (Runqueue), `tasklist_lock`, `rf` (Runqueue flags).
*   **Risque de régression** : **Élevé**.
    *   **Verrouillage** : L'utilisation de `scoped_guard(write_lock_irq, &tasklist_lock)` bloque l'ajout/suppression de processus pendant la mise à jour. Sur un système très réactif, cela peut causer des latences visibles.
    *   **Boucle** : `for_each_process` parcourt *tous* les processus. Sur un système chargé, cela peut être coûteux.
    *   **Verrouillage imbriqué** : `task_rq_lock` est appelé pour chaque tâche. Cela augmente le temps de rétention des verrous de runqueue.
*   **Effet 2 cœurs/4 Mo L2** :
    *   **CPU** : Sur 2 cœurs, le `write_lock_irq` désactive les interruptions et bloque l'acquisition de la liste des tâches. Cela peut impacter la réactivité des tâches sur les deux cœurs simultanément.
    *   **Cache L2** : L'accès séquentiel à la liste des tâches est efficace, mais la mise à jour des poids (`reweight_task_by_prio`) touche à la structure `task_struct` qui peut être dispersée. Avec 4 Mo L2, la "cache thrashing" est possible si le nombre de processus est élevé, car les structures ne tiennent pas toutes en cache.

### 3. Gestionnaires Sysctl (`sched_bore_update_handler`, etc.)

*   **Rôle** : Points d'entrée pour modifier les paramètres BORE via `/proc/sys/`.
*   **Structure/Variable** : `ctl_table`, `sched_bore_key` (static key), `sched_burst_protect_slice_cond_key`, etc.
*   **Risque de régression** : **Moyen à Élevé**.
    *   **Synchronisation** : `sched_bore_update_handler` appelle `readjust_all_task_weights()` *après* avoir activé/désactivé la static key. Cela signifie que la mise à jour des poids se fait avec la nouvelle politique active. C'est généralement correct, mais la section critique de `readjust_all_task_weights` est lourde.
    *   **Static Keys** : L'activation/désactivation des `static_branch` est atomique et rapide, mais doit être cohérente avec l'état des tâches.
*   **Effet 2 cœurs/4 Mo L2** :
    *   **Latence** : L'appel à `readjust_all_task_weights()` depuis un contexte utilisateur (sysctl) peut introduire une latence significative (plusieurs ms) car il parcourt tous les processus. Sur un Celeron N4020, cela peut causer des "stutters" visibles si l'utilisateur modifie le paramètre pendant une charge légère.
    *   **Overhead** : Les static keys sont optimisées pour la lecture. L'impact sur les 2 cœurs est minimal une fois la clé activée.

### 4. Configuration Sysctl (`sched_bore_sysctls`)

*   **Rôle** : Définition des entrées `/proc/sys/kernel/sched_bore_*`.
*   **Structure/Variable** : `ctl_table`, pointeurs vers les variables globales (`sched_bore`, `sched_burst_inherit_type`, etc.).
*   **Risque de régression** : **Faible**. C'est une déclaration de configuration.
*   **Effet 2 cœurs/4 Mo L2** :
    *   **Mémoire** : Occupation mémoire très faible.
    *   **Performance** : Aucun impact direct sur la performance d'exécution, seulement sur la flexibilité de configuration.

### Synthèse pour Celeron N4020 (2 cœurs, 4 Mo L2, 6 W)

| Aspect | Analyse |
| :--- | :--- |
| **Performance CPU** | **Dégradée lors des mises à jour**. La fonction `readjust_all_task_weights()` est une opération O(N) sur la liste des tâches avec verrouillage global. Sur un processeur faible, cela peut causer des latences de planification perceptibles. |
| **Mémoire (L2)** | **Gestion acceptable**. Les structures BORE ajoutent de la complexité aux `task_struct`. Avec 4 Mo L2, la densité des processus peut entraîner des défauts de cache (cache misses) lors des mises à jour de poids, ralentissant les cœurs. |
| **Stabilité** |

---

## Fragment 5

### Analyse du Fragment 4 : Interface Sysctl BORE

Ce fragment définit les points de contrôle (sysctls) pour ajuster dynamiquement les paramètres du scheduler BORE via `/proc/sys/kernel/`.

#### 1. Analyse ligne par ligne / bloc par bloc

| Paramètre Sysctl | Structure/Variable | Rôle | Risque & Impact (Celeron N4020) |
| :--- | :--- | :--- | :--- |
| `sched_burst_penalty_offset` | `u8` (8 bits) | Décalage de pénalité pour les tâches en "burst". Limite : 6 bits (`maxval_6_bits`). | **Faible**. `u8` est léger. Sur 2 cœurs, la précision fine n'est pas critique. Risque de régression : nul si la borne est respectée. |
| `sched_burst_penalty_scale` | `uint` (32 bits) | Facteur d'échelle de la pénalité. Limite : 12 bits (`maxval_12_bits`). | **Faible**. Permet d'ajuster l'agressivité. Sur N4020, une valeur trop haute peut surcharger le calcul de pénalité, mais la limite de 12 bits protège. |
| `sched_burst_cache_lifetime` | `uint` (32 bits) | Durée de vie en cache des données de burst. | **Moyen**. Sur 4 Mo L2, une valeur trop élevée peut garder des données de processus inactifs en cache, augmentant la latence pour les tâches actives. Vérifier la valeur par défaut. |
| `sched_burst_protect_slice_lv` | `u8` (0-3) | Niveau de protection de la tranche de temps pour les tâches burst. | **Faible**. Valeur binaire/entière simple. Affecte la décision de préemption. Sur 2 cœurs, un niveau élevé peut nuire à la réactivité des tâches interactives. |
| `sched_credit_cap_us` | `uint` (32 bits) | Plafond de crédit en microsecondes. Handler personnalisé. | **Critique**. Si la valeur est trop élevée, le scheduler peut allouer trop de CPU à une tâche, causant de la latence sur l'autre cœur. Le handler doit valider les limites pour éviter la division par zéro ou les boucles infinies. |

#### 2. Impact sur Celeron N4020 (2 cœurs, 4 Mo L2, 6 W)

*   **Charge CPU (2 cœurs) :**
    *   Les paramètres `penalty_offset` et `penalty_scale` influencent directement la décision de préemption. Sur un processeur à faible puissance, une pénalité mal calibrée peut entraîner une **sur-préemption**, augmentant la surcharge de commutation de contexte (context switch overhead).
    *   `sched_burst_protect_slice_lv` doit être conservé bas (0 ou 1) pour éviter de bloquer un cœur entier sur une tâche burst au détriment de l'autre.

*   **Cache L2 (4 Mo) :**
    *   `sched_burst_cache_lifetime` est le paramètre le plus sensible. Une valeur trop élevée maintient les données des processus "burst" dans le L2, réduisant l'espace disponible pour les tâches critiques. Sur un N4020 avec seulement 4 Mo L2, cela peut dégrader les performances globales.
    *   **Recommandation :** Garder cette valeur modérée (ex: < 100 ms) pour favoriser la fraîcheur du cache.

*   **Consommation (6 W) :**
    *   L'impact direct sur la consommation est indirect. Une meilleure gestion des bursts (via `penalty_scale`) peut permettre au CPU de revenir plus vite à des états de faible activité (C-states) si les tâches burst sont correctement isolées.

#### 3. Risques de Régression

1.  **NON VERIFIE** : Les handlers `sched_burst_protect_slice_lv_update_handler` et `sched_credit_cap_us_update_handler` doivent être robustes. S'ils ne valident pas correctement les entrées, ils peuvent corrompre l'état du scheduler.
2.  **NON VERIFIE** : La cohérence des valeurs par défaut avec les limites (`extra1`, `extra2`). Si une valeur par défaut dépasse la limite, le sysctl échouera au démarrage.
3.  **NON VERIFIE** : L'impact de `sched_burst_cache_lifetime` sur la fragmentation du cache L2. Sur un petit cache, une gestion trop agressive peut être contre-productive.

#### 4. Conclusion

Ce fragment expose des tunings importants pour l'adaptation de BORE aux contraintes matérielles. Sur un N4020 :
*   **Priorité 1** : Vérifier que `sched_burst_cache_lifetime` a une valeur par défaut conservatrice pour préserver le L2.
*   **Priorité 2** : S'assurer que `sched_credit_cap_us` ne permet pas de monopoliser un cœur entier pendant de longues périodes.
*   **Priorité 3** : Tester la réactivité avec `sched_burst_protect_slice_lv` à 0 ou 1.

Le code lui-même est standard pour une interface sysctl, mais la sécurité dépend entièrement de la validation dans les handlers personnalisés (NON VERIFIE dans ce diff).

---

# kernel/sched/build_utility.c

## Fragment 1

## Fragment 0 — `kernel/sched/build_utility.c`

| Ligne `+` | Rôle | Structures / variables | Risque de régression | Effet Celeron N4020 — 2 cœurs / 4 Mo L2 |
|---|---|---|---|---|
| `#ifdef CONFIG_SCHED_BORE` | Garde de compilation : n’active l’include que si l’option BORE est définie. | Aucune structure/variable créée ici. Définition

---

# kernel/sched/core.c

## Fragment 1

Audit du fragment 0 (`kernel/sched/core.c`) pour **Intel Celeron N4020** (2 cœurs / 2 threads, 4 Mo L2 partagé, TDP 6 W).

---

### 1. Inclusion conditionnelle de l'en-tête (`@@ -99,6 +99,10 @@`)
```c
+#ifdef CONFIG_SCHED_BORE
+#include <linux/sched/bore.h>
+#endif /* CONFIG_SCHED_BORE */
```
* **Rôle :** Expose les déclarations et prototypes BORE (`effective_prio_bore()`, `sched_init_bore()`, etc.) dans `core.c` uniquement lorsque `CONFIG_SCHED_BORE` est activé.
* **Structures / variables :** Symbole Kconfig `CONFIG_SCHED_BORE`. Le contenu de `<linux/sched/bore.h>` (champs ajoutés à `task_struct`/`sched_entity`, sysctls, inline helpers) est **NON VERIFIE**.
* **Risque de régression :** Nul si `CONFIG_SCHED_BORE` est désactivé. Si activé, dépend d'éventuelles collisions de noms ou dépendances d'en-têtes dans `bore.h` (**NON VERIFIE**).
* **Effet 2 cœurs / 4 Mo L2 / 6 W :** Aucun à l'exécution (directive préprocesseur).

---

### 2. Calcul de priorité dans `set_load_weight()` (`@@ -1533,7 +1537,11 @@`)
```c
+#ifdef CONFIG_SCHED_BORE
+	int prio = effective_prio_bore(p);
+#else /* !CONFIG_SCHED_BORE */
 	int prio = p->static_prio - MAX_RT_PRIO;
+#endif /* CONFIG_SCHED_BORE */
```
* **Rôle :** Remplace l'indice de priorité statique CFS/EEVDF (`p->static_prio - MAX_RT_PRIO`, normalement `0..39`) par `effective_prio_bore(p)` lors du calcul du poids (`struct load_weight lw`) de la tâche `p`.
* **Structures / variables :**
  * Visibles : `struct task_struct *p`, `bool update_load`, `int prio`, `struct load_weight lw`, `p->static_prio`, `MAX_RT_PRIO`.
  * **NON VERIFIE :** L'implémentation de `effective_prio_bore(p)` (formule du burst score, bornes retournées), la suite de `set_load_weight()` (indexation de `sched_prio_to_weight[]`/`sched_prio_to_wmult[]`), et tous les sites d'appel de `set_load_weight()` / `reweight_task()`.
* **Risque de régression :**
  * **Accès hors limites (critique) :** En aval dans `set_load_weight()` (hors diff), `prio` sert généralement d'index dans des tables de taille 40 (`sched_prio_to_weight`). Si `effective_prio_bore(p)` ne borne pas strictement le retour dans `[0, 39]`, il y a risque de lecture OOB/corruption mémoire (**NON VERIFIE**).
  * **Cohérence du poids sur la runqueue :** Si BORE rappelle `set_load_weight()` dynamiquement selon le burst, toute modification de `se.load` sans mise à jour cohérente sous verrou `rq` (`update_load`, `reweight_entity`) fausserait la comptabilité de charge et la progression du `vruntime` (**NON VERIFIE**).
  * **Tâches `SCHED_IDLE` :** Le `if (task_has_idle_policy(p))` suit immédiatement ; si `effective_prio_bore(p)` suppose une tâche `SCHED_NORMAL` ou produit des effets de bord avant ce test, cela reste **NON VERIFIE**.
* **Effet 2 cœurs / 4 Mo L2 / 6 W :**
  * **Ordonnancement 2 cœurs (sans SMT) :** Dès que plus de 2 tâches sont exécutables, ajuster dynamiquement le poids via `effective_prio_bore(p)` favorise les tâches à faible burst (UI, audio, entrées) face aux threads lourds qui saturent les 2 cœurs, améliorant la latence perçue.
  * **Cache L2 (4 Mo partagé) & enveloppe 6 W :** Des réévaluations fréquentes de `set_load_weight()` et une préemption plus agressive peuvent augmenter le taux de changements de contexte. Sur 4 Mo de L2 partagé, un basculement excessif évince les lignes chaudes des tâches de fond et sollicite davantage le contrôleur mémoire/fréquences (impact thermique sur 6 W dépendant de l'hystérésis et de la fréquence d'appel, **NON VERIFIE**).

---

### 3. Initialisation dans `sched_init()` (`@@ -8993,6 +9001,10 @@`)
```c
+#ifdef CONFIG_SCHED_BORE
+	sched_init_bore();
+#endif /* CONFIG_SCHED_BORE */
```
* **Rôle :** Initialise l'état de BORE très tôt au démarrage du noyau dans `sched_init()`, après les `BUG_ON` de hiérarchie des `sched_class` (dont `ext_sched_class`) et juste avant `wait_bit_init()`.
* **Structures / variables :**
  * Visibles : `ext_sched_class`, `idle_sched_class`, `wait_bit_init()`, `CONFIG_FAIR_GROUP_SCHED`.
  * **NON VERIFIE :** Corps de `sched_init_bore()`, annotation `__init` éventuelle, structures globales/per-CPU ou champs de `init_task` initialisés.
* **Risque de régression :**
  * **Dépendances d'amorçage :** `sched_init()` s'exécute tôt dans `start_kernel()`. À cet endroit précis, la boucle d'initialisation des `rq` par CPU et `init_idle()` (plus bas dans `sched_init()`, **NON VERIFIE**) n'ont peut-être pas encore eu lieu. Si `sched_init_bore()` accède aux `rq` ou effectue une allocation non disponible à ce stade, risque de crash au boot (**NON VERIFIE**).
* **Effet 2 cœurs / 4 Mo L2 / 6 W :** Exécuté une seule fois au boot ; aucun impact en régime établi sur le L2, la contention des 2 cœurs ou la consommation.

---

# kernel/sched/fair.c

## Fragment 1

_sched_base_slice`.
        *   *Risque de régression*: Si `CONFIG_MIN_BASE_SLICE_NS` est bas ou `HZ` élevé, granularité modifiée.
        *   *Impact N4020*:

---

## Fragment 2

Voici l'analyse détaillée du fragment de diff pour le scheduler BORE, optimisée pour un Celeron N4020 (architecture Atom Goldmont, 2 cœurs, faible puissance de calcul, priorité à la réactivité).

### 1. `reweight_task_fair` (Lignes 5089-5103)
*   **Rôle :** Change la visibilité de la fonction `reweight_task_fair` de `static` à `global` (`void`) si `CONFIG_SCHED_BORE` est actif.
*   **Structure/Variable :** `struct rq`, `struct task_struct`, `struct load_weight`.
*   **Risque de régression :** **Faible**. C'est une modification de signature/visibilité standard pour permettre à `kernel/sched/bore.c` d'appeler cette fonction.
*   **Effet N4020 :** Négligeable directement. Permet au module BORE de recalibrer le poids des tâches, essentiel pour la gestion de la "charge" sur des cœurs aux performances limitées.

### 2. `place_entity` - Initialisation de `vslice` (Ligne 6485)
*   **Rôle :** Initialise `vslice` à 0 au lieu de le laisser non initialisé.
*   **Structure/Variable :** `u64 vslice`.
*   **Risque de régression :** **Nul**. Correction de compilation/avertissement.
*   **Effet N4020 :** Négligeable.

### 3. `place_entity` - Gestion Futex et Burst (Lignes 6614-6634)
*   **Rôle :**
    1.  Si la tâche attend un futex (`bore.futex_waiting`), saute le calcul de `vslice` (`goto vslice_found`).
    2.  Si BORE est actif, décale `vslice` (réduit la tranche de temps) lors d'un réveil (`ENQUEUE_WAKEUP`) ou d'une initialisation.
*   **Structure/Variable :** `task_struct::bore::futex_waiting`, `sched_bore_key` (static key).
*   **Risque de régression :** **Moyen**. Le `goto` modifie le flux de contrôle. Si la logique de futex est mal gérée, une tâche peut obtenir une tranche de temps anormale.
*   **Effet N4020 :** **Positif**. Sur un CPU faible, éviter de recalculer `calc_delta_fair` pour les tâches bloquées sur E/S (futex) économise des cycles CPU. La réduction de `vslice` au réveil aide à éviter que les tâches "bruyantes" ne monopolisent les 2 cœurs immédiatement.

### 4. `place_entity` - Crédit de priorité (Lignes 6634-6646)
*   **Rôle :** Si BORE est actif ET que la priorité de crédit (`sched_credit_key`) est active, et que la tâche se réveille, on soustrait un "crédit" au deadline (`se->deadline`) si ce crédit existe.
*   **Structure/Variable :** `sched_credit_key`, `bore_credit_ns()`, `se->deadline`.
*   **Risque de régression :** **Faible**. Logique conditionnelle stricte.
*   **Effet N4020 :** **Positif**. Permet aux tâches interactives (crédit positif) de passer devant les tâches de fond plus rapidement, améliorant la sensation de réactivité sur un matériel limité.

### 5. `requeue_delayed_entity` - Ajout de `flags` (Lignes 8259-8283)
*   **Rôle :** Ajout du paramètre `flags`. Si BORE est actif, force le flag `ENQUEUE_WAKEUP` lors de la réinsertion d'une entité retardée.
*   **Structure/Variable :** `flags` (int).
*   **Risque de régression :** **Faible**. Nécessite la mise à jour des appelants (vérifié dans les lignes suivantes).
*   **Effet N4020 :** Assure que les tâches réinsérées sont traitées comme des tâches réveillées, activant les mécanismes de burst protection de BORE.

### 6. `enqueue_task_fair` et `requeue_delayed_entity` appelants (Lignes 8367-8387)
*   **Rôle :** Mise à jour des appels à `requeue_delayed_entity` pour passer les `flags` existants.
*   **Structure/Variable :** `flags` dans `enqueue_task_fair`.
*   **Risque de régression :** **Nul**. Simple propagation de paramètre.
*   **Effet N4020 :** Négligeable.

### 7. `dequeue_task_fair` - Gestion du sommeil et Burst (Lignes 8557-8575)
*   **Rôle :**
    1.  Si la tâche dort (`DEQUEUE_SLEEP`) et est courante (`rq->cfs.curr`), met à jour ses statistiques EEVDF.
    2.  Note le sommeil (`bore_note_sleep`) et redémarre le burst (`restart_burst_bore`).
*   **Structure/Variable :** `rq->cfs.curr`, `bore_note_sleep`, `restart_burst_bore`.
*   **Risque de régression :** **Faible**. La vérification `rq->cfs.curr == &p->se` est cruciale pour éviter de mettre à jour la mauvaise entité.
*   **Effet N4020 :** **Critique**. Sur un N4020, les transitions sommeil/réveil sont fréquentes. `restart_burst_bore` permet de "nettoyer" la pénalité de burst d'une tâche qui s'est endormie, empêchant les tâches de fond de fausser la priorité des tâches interactives au réveil.

### 8. `wakeup_preempt_fair` - Préemption basée sur le poids (Lignes 10456-10466)
*   **Rôle :** Si la tâche qui se réveille (`pse`) est "plus lourde" (plus interactive selon BORE)

---

# kernel/sched/sched.h

## Fragment 1

### Audit de `kernel/sched/sched.h` (Fragment 0 — BORE)

#### 1. Analyse ligne par ligne

##### Bloc 1 (`@@ -2305,7 +2305,11 @@`)
* **`+#ifdef CONFIG_SCHED_BORE` / `+#else` / `+#endif`** : conditionne les déclarations de mise à jour du dimensionnement des tranches de temps (*slices*) selon l'activation de BORE.
* **`+extern void sched_update_min_base_slice(void);`** : déclare une nouvelle fonction sans valeur de retour (`void`) remplaçant `sched_update_scaling()` lorsque `CONFIG_SCHED_BORE` est actif. Son implémentation et ses points d'appel sont **NON VERIFIE**.
* **`extern int sched_update_scaling(void);`** (conservé uniquement dans la branche `#else /* !CONFIG_SCHED_BORE */`) : retiré de la visibilité publique sous `CONFIG_SCHED_BORE`. L'impact sur le code appelant existant (ex. gestionnaires `sysctl` ou initialisation) est **NON VERIFIE**.

##### Bloc 2 (`@@ -3264,7 +3268,12 @@`)
* **`+extern unsigned int sysctl_sched_min_base_slice;`** : expose une nouvelle variable globale non signée représentant vraisemblablement la borne minimale de la tranche de base (*base slice*) sous `CONFIG_SCHED_BORE`. Sa valeur par défaut, ses bornes et son utilisation algorithmique sont **NON VERIFIE**.
* **`+extern __read_mostly uint sysctl_sched_base_slice;`** : modifie la déclaration existante de `sysctl_sched_base_slice` (à la place de `extern unsigned int sysctl_sched_base_slice;` conservé dans `#else`) :
  * Ajout de l'attribut **`__read_mostly`**, plaçant la variable dans la section `.data..read_mostly` (comme `sysctl_sched_nr_migrate` et `sysctl_sched_migration_cost` juste au-dessus).
  * Changement de syntaxe de type **`unsigned int` → `uint`** (alias noyau usuel, mais la présence de son `typedef` dans les en-têtes inclus avant ce point est **NON VERIFIE** ici).

---

#### 2. Risques de régression

* **Incohérence de compilation / section mémoire** :
  * Si un fichier `.c` appelle encore `sched_update_scaling()` sans garde `#ifdef CONFIG_SCHED_BORE`, la compilation échouera sous `CONFIG_SCHED_BORE=y`. (**NON VERIFIE** sans le reste du patch).
  * Si la définition de `sysctl_sched_base_slice` dans le `.c` correspondant ne porte pas l'attribut `__read_mostly` (ou diffère sur `uint` / `unsigned int` selon les options de compilation), le compilateur/éditeur de liens peut émettre un avertissement ou une erreur de conflit de section/déclaration (**NON VERIFIE**).
  * Si `sysctl_sched_base_slice` est écrite fréquemment au runtime (ex. recalcul dynamique — **NON VERIFIE**), l'attribut `__read_mostly` est contre-productif car il dégrade la localité des données en écriture dans `.data..read_mostly`.
* **Symétrie `!CONFIG_SCHED_BORE`** : aucun risque lorsque `CONFIG_SCHED_BORE` est désactivé, les déclarations originales étant préservées à l'identique dans les branches `#else`.
* **Risques comportementaux (latence, famine, préemption)** : **NON VERIFIE** depuis ce seul fichier d'en-tête.

---

#### 3. Effet sur Celeron N4020 (2 cœurs, 4 Mo L2, 6 W)

* **Cohérence de cache et *false sharing*** :
  * Marquer `sysctl_sched_base_slice` en `__read_mostly` l'isole des variables fréquemment écrites de `.data`. Sur 2 cœurs partageant un cache L2 unifié de 4 Mo (tout en ayant des caches L1 privés — architecture **NON VERIFIE** dans le diff), cela réduit le risque de *false sharing* et d'invalidations de lignes L1 si cette variable est lue sur le chemin critique du *scheduler*.
  * À l'inverse, `sysctl_sched_min_base_slice` n'est **pas** marquée `__read_mostly` dans cette déclaration : si elle est lue fréquemment par les 2 cœurs et placée à côté d'une variable souvent modifiée dans `.data`, elle reste exposée à du *false sharing* (disposition réelle en mémoire et fréquence de lecture : **NON VERIFIE**).
* **Impact énergétique (6 W) et ordonnancement** : l'effet réel de `sched_update_min_base_slice()` et de `sysctl_sched_min_base_slice` sur la fréquence de préemption, les changements de contexte, l'empreinte L2 et la consommation dans l'enveloppe de 6 W dépend entièrement de la logique implémentée dans les fichiers `.c` : **NON VERIFIE**.
