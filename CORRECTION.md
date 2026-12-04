# Correction du TP 4

Ce document explique **pourquoi** chaque correction a été faite. Le code, lui, est sur
`main`. Pour voir ce qui a changé ticket par ticket, lancez
`git log --oneline --first-parent main`, puis `git show <commit>` sur la ligne du
ticket.

Une idée revient à chaque ticket : un outil de reporting ou de monitoring ne vaut que
par ce qu'il montre **vraiment**. Une CI verte, un rapport sans tendance, une courbe de
débit trop basse : chaque fois, il fallait se demander ce que l'outil cachait.

## Avant les tickets - le scan ZAP était rouge sur `main`

Dès le premier push, le job `securite-api` échouait, sur `main` comme sur toutes les
Pull Requests. Le scan bloquant du TP 3 relevait trois alertes sur la page d'accueil :
**10063** (pas de `Permissions-Policy`), **90004** (pas de COEP, COOP, CORP) et
**10055** (CSP sans `form-action` ni `base-uri`, qui ne se replient pas sur
`default-src`). Le code de départ reprenait des en-têtes incomplets.

Corrigé dans `ServeurApi.envoyer`, avec le même bloc que la correction du TP 3 (branche
`entetes-securite`). Si votre job était rouge pour cette raison, ce n'était pas votre
travail du TP 4 qui était en cause.

## MED-401 - Un rapport de tests lisible

**Étape 1.** `allure-junit5` (2.35.5) en dépendance de test, et
`allure.results.directory` dans la configuration de surefire : les résultats arrivent
dans `target/allure-results`.

**Étape 2.** Un `@Epic` par classe de test (Emprunts, Pénalités, Relances, Catalogue,
Réservations), un `@Feature` sauf pour les réservations, et dans
`ServiceReservationTest` un `@Story` par règle à la place des commentaires `// R1`.
Le test qui vérifie que la plus ancienne réservation est servie a **deux** `@Story`
(R4 et R5). Les tests des deux zones floues vont avec la règle qu'ils précisent (R1
et R3). Sont `CRITICAL` les règles dont la violation gêne un usager : R1, R4/R5 et
l'exemple de la spec (R9).

**Étape 3 : le test qui ment.** `CalculateurPenalitesTest.dix_jours_de_retard_sur_un_livre_coutent_1_40`.

- **Ce qu'Allure montre.** Sur six lancements sans `clean`, il a été exécuté neuf
  fois : trois échecs, chacun suivi d'une relance verte. La marque
  **Status changed after retry** et l'onglet **Retries** le montrent. Le rapport de
  surefire, lui, n'affichait que `Tests run: 1` pour sa classe.
- **Pourquoi il échoue.** Il tire la catégorie d'adhérent au hasard et attend 1,40 €.
  Une fois sur trois, il tombe sur `ENFANT`, qui ne paie jamais de pénalité. Ce n'est
  pas un test malchanceux, c'est un **test faux** : sa règle n'est vraie que pour deux
  catégories sur trois.
- **Pourquoi la CI était verte.** Le commit `6d81c9e` a ajouté
  `rerunFailingTestsCount=2` : Maven relançait le test jusqu'à ce qu'il passe. La CI
  n'était rouge que si les trois essais tombaient sur `ENFANT`, une chance sur 27.
- **La correction.** On corrige **le test**, pas le code : la règle métier est juste,
  un enfant ne paie pas. Le test devient paramétré (`@ParameterizedTest` et
  `@EnumSource` sur `ADULTE` et `ETUDIANT`) : les deux catégories payantes sont
  vérifiées **à chaque exécution**. Le cas `ENFANT` a déjà son propre test.
  `rerunFailingTestsCount` est supprimé.

Après correction : cinq lancements, aucun échec, aucune relance.

**Débrief : `rerunFailingTestsCount` a rendu la CI verte. Qu'a-t-il caché ?** Un test
faux. Relancer un test jusqu'à ce qu'il passe, c'est choisir le résultat qui arrange.
C'est le même problème que le test « rouge lundi, vert mardi » du TP 1 : un test
instable se **corrige**, il ne se relance pas. Et le jour où un autre test deviendra
instable, la relance le cachera aussi.

## MED-402 - Un historique entre deux runs

**La publication.**
- Dans `tests-unitaires`, le step « Résultats Allure » garde `target/allure-results/`
  comme artefact, avec `if: ${{ !cancelled() && matrix.os == 'ubuntu-latest' }}` :
  **même si des tests échouent** (c'est là qu'on a besoin du rapport), et **seulement
  sur Ubuntu** (avec les résultats de Windows, chaque test apparaîtrait deux fois).
- Le job `rapport-allure` (`needs: tests-unitaires`, sur un push sur `main`) récupère
  l'artefact, installe **Allure 2.46.2**, lance
  `allure generate allure-results -o allure-report --clean`, et publie le rapport sur
  GitHub Pages : https://eseid.github.io/tp-04-mediatheque-correction/

**La tendance.** Après trois pushs sur `main`, le graphique **Trend** n'avait
toujours **qu'un point**. En local, on comprend pourquoi : `allure generate` écrit un
dossier `allure-report/history/` (cinq petits fichiers JSON : `history.json`,
`history-trend.json`, `duration-trend.json`, `categories-trend.json`,
`retry-trend.json`). Au `generate` suivant, Allure le lit **dans les résultats**,
ajoute le run courant, et écrit un nouveau `history/`. Dans la CI, le runner est neuf
à chaque run : il n'y avait jamais de `history/`, chaque rapport repartait de zéro et
remplaçait le précédent sur Pages.

Le seul endroit où le rapport précédent existe encore, c'est **sur Pages**. Le step
« Récupérer l'historique du rapport précédent » télécharge ses cinq fichiers
`history/` (adresse donnée par `${{ steps.pages.outputs.base_url }}`) et les dépose
dans `allure-results/history/`, **avant** « Générer le rapport ». Au premier run, rien
n'est publié : chaque `curl` échoue, le step affiche « Pas encore d'historique » et
continue (`|| echo`). Ensuite : deux points, puis trois au push suivant.

**Pourquoi seulement sur un push sur `main` ?** Le rapport publié est celui de la
branche principale. Une Pull Request qui publierait le sien écraserait celui de
`main` et mélangerait les historiques. L'environnement `github-pages` n'accepte
d'ailleurs, par défaut, que la branche principale.

**Pourquoi Allure 2.46.2, et pas la dernière version ?** Pour la même raison que Hurl
et JMeter au TP 3 : avec « la dernière version », la CI peut changer de comportement un
matin sans que personne ait touché au dépôt.

**Débrief : pourquoi une tendance est-elle plus utile qu'un rapport ?** Un rapport dit
« 45 tests verts aujourd'hui ». Une tendance dit « le nombre de tests baisse », « les
durées augmentent », « ce test change de statut d'un run à l'autre ». Ce sont ces
signaux qui annoncent un problème, avant qu'il casse. Et garder un historique demande
un effort dans une CI jetable : il faut le stocker quelque part.

## MED-403 - Observer l'API avec Prometheus

**La configuration.** `monitoring/prometheus.yml` : `scrape_interval: 5s`,
`job_name: mediatheque-api`, `metrics_path: /metrics`, cible `localhost:8080`. La cible
est `UP` dans **Status → Target health**.

**Les trois requêtes**, pendant la charge `perf/consultation.jmx` (20 usagers, 120 s) :

| Mesure | Requête PromQL | Valeur au plateau |
|---|---|---|
| Débit | `sum(rate(mediatheque_http_requests_total[1m]))` | 100 req/s |
| Taux d'erreurs (5xx) | `sum(rate(mediatheque_http_requests_total{status=~"5.."}[1m])) / sum(rate(mediatheque_http_requests_total[1m])) or vector(0)` | 0 |
| P95 | `histogram_quantile(0.95, sum by (le) (rate(mediatheque_http_request_duration_seconds_bucket[1m])))` | environ 8 ms |

Deux détails :
- sans `or vector(0)`, la requête du taux d'erreurs donne un résultat **vide**, et
  non 0 : quand il n'y a aucune erreur 5xx, la série n'existe pas ;
- JMeter annonce près de 30 % d'erreurs : ce sont des **404**, des codes de documents
  tirés au hasard qui n'existent pas. Ce sont des erreurs du client, pas du serveur :
  l'API n'est pas en cause.

**Le piège : la cardinalité.** Avant la correction, le débit paraissait beaucoup trop
faible. `count({__name__=~"mediatheque_http.*"})` donnait **167 790 séries** après une
seule charge de deux minutes, et **Status → TSDB status** montrait 11 186 valeurs pour
l'étiquette `path`.

- **La cause.** `path` contenait le chemin complet, code du document compris
  (`/api/documents/L-01234`). Chaque document consulté créait ses propres séries,
  multipliées par les seaux (`le`) de l'histogramme. Chaque série ne recevait qu'un ou
  deux échantillons : `rate()` ne pouvait plus calculer un débit juste.
- **La correction.** `ServeurApi.route()` remplace le chemin par le **gabarit de la
  route** (`/api/documents/{code}`). Les chemins inconnus, ceux des robots et des
  scanners, sont regroupés sous `autre`. `RouteTest` vérifie qu'aucun identifiant
  n'entre dans l'étiquette.
- **Après : 31 séries**, et ce nombre reste stable d'une charge à l'autre.

**Piège Windows.** Supprimer le dossier `data/` pendant que Prometheus tourne le laisse
à moitié effacé, et Prometheus refuse ensuite de démarrer. Arrêtez-le toujours avant.

**Débrief : pourquoi Prometheus souffre-t-il d'une étiquette qui contient un
identifiant ?** Chaque combinaison de valeurs d'étiquettes est une série, gardée en
mémoire et stockée à part. Un identifiant crée autant de séries que de valeurs : la
mémoire explose, les requêtes ralentissent, et `rate()` ne veut plus rien dire. Une
étiquette décrit une **catégorie** (route, statut, méthode), jamais une **instance**
(document, adhérent, identifiant de requête). Pour suivre une instance, on utilise des
logs, pas des métriques.

## MED-404 - Un tableau de bord et une alerte

**Le tableau de bord** « API de la médiathèque » : débit par route, taux d'erreurs
5xx, et P95 par route (légende `{{path}}`, une courbe par route). Exporté en JSON dans
`monitoring/grafana/dashboards/api-mediatheque.json`, avec la source de données
désignée par son uid `prometheus`. N'activez pas **Share dashboard with another
instance** à l'export : l'option retire le lien vers la source de données, et le
tableau de bord rechargé depuis le dépôt n'affiche plus rien.

**L'alerte** « Recherche lente (P95 > 300 ms) », dans
`monitoring/grafana/provisioning/alerting/recherche-lente.yml` :
- la condition : le P95 de `path="/api/documents"` au-dessus de 0,3 s ;
- `for: 1m` : la condition doit durer une minute avant que l'alerte sonne ;
- évaluée toutes les 10 secondes ;
- pas de donnée : **Normal** (la nuit, personne ne cherche) ; erreur d'exécution :
  **Error**.

Après l'export, deux choses à corriger à la main dans le YAML : le dossier était vide
(`folder: ""`), et l'uid aléatoire a été remplacé par `recherche-lente`.

**La preuve que c'est versionné.** Règle et tableau de bord supprimés dans Grafana, puis
Grafana redémarré : les deux reviennent, la règle avec la provenance `file`.

**La régression du TP 3**, rejouée sur une branche jamais mergée (`synchronized` et
titres recalculés à chaque recherche), sous `perf/recherche.jmx` avec 20 usagers :

| Heure | État de l'alerte | P95 de la recherche | Débit |
|---|---|---|---|
| 14:32 | Pending | 975 ms | 30 req/s |
| 14:33:00 | **Firing** | 975 ms | 30 req/s |
| 14:39:33 (API corrigée, même charge) | Normal | 29 ms | jusqu'à 240 req/s |

Au redémarrage de l'API corrigée, le P95 a dépassé 300 ms pendant 40 secondes, le
temps que Java chauffe. C'est moins que la minute d'attente : l'alerte n'a pas sonné.
C'est exactement le rôle de `for: 1m`. Une alerte qui sonne pour un pic isolé finit
ignorée, comme un test instable.

**Pièges rencontrés.**
- Grafana lancé depuis le dossier où il est dézippé cherche sa configuration au
  mauvais endroit : lancez-le depuis la racine du dépôt.
- Prometheus arrêté : la règle passe en **Error**. C'est voulu : avec « Normal », la
  panne du monitoring passerait inaperçue.
- Charge terminée : la règle repasse en **Normal** faute de données, même avec l'API
  encore lente. Une alerte qui se tait ne prouve pas que le problème est réglé.

**Débrief : avec cette alerte, qui aurait découvert la régression du TP 3 ?**
L'équipe, une minute après la mise en production, au lieu de Nadia, le samedi suivant.
Et le seuil de 300 ms ne sort pas d'un chapeau : il vient du contrat (`docs/API.md`).
La même exigence est testée dans la CI (job `performance` du TP 3) et surveillée en
production ici.

## MED-405 (bonus) - La matrice de traçabilité

`scripts/tracabilite.sh` construit le tableau à partir de deux sources :
- les **règles**, lues dans `docs/SPEC_RESERVATION.md` (les lignes `- **R1.** ...`),
  pas recopiées à la main : une règle ajoutée à la spec apparaît au run suivant, même
  sans test ;
- les **tests**, lus dans les résultats Allure du run avec `jq` : chaque
  `*-result.json` contient le statut du test et ses étiquettes, dont `story`, posée
  par `@Story` en MED-401.

Une ligne par règle : nombre de tests, réussis, en échec, et l'état (✅, 🔴 en échec, ou
❌ aucun test). Un test qui porte deux `@Story` compte pour chacune.

Dans `tests-unitaires` (Ubuntu, même si des tests échouent), deux steps : la matrice
ajoutée au **résumé du run** (`$GITHUB_STEP_SUMMARY`), et l'artefact `tracabilite`.
Résultat : R1 à R9 en ✅, avec 3, 2, 3, 1, 1, 2, 1, 2 et 1 tests.

**Débrief : qui lit cette matrice, et à quoi lui sert-elle ?** Ceux qui ne lisent pas
le code : Nadia, le chef de projet, un auditeur. Elle répond à « chaque règle de la
spec est-elle testée, et est-ce qu'elle passe ? » sans ouvrir un fichier de test.
Écrite à la main dans un tableur, elle serait fausse au bout de deux semaines. Générée
à chaque run, elle ne peut pas être obsolète : c'est de la documentation as code.

## Le fil des quatre TP

1. **TP 1** : une CI fiable, qui tourne dans un environnement neutre.
2. **TP 2** : des tests qui vérifient vraiment, même écrits par une IA.
3. **TP 3** : tester ce que l'utilisateur voit (API, performance, sécurité).
4. **TP 4** : voir l'état des tests dans le temps, et l'état de la production en
   direct.

Chaque fois, l'outil a trouvé ce qu'on lui demandait de chercher. C'est à vous de
décider ce qu'il faut chercher.
