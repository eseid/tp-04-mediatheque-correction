# TP 4 - Notes

Exemple de `NOTES.md` attendu : quelques lignes par ticket.

## MED-401 - Un rapport de tests lisible

- Allure branché sur surefire (`allure-junit5` 2.35.5, résultats dans
  `target/allure-results`). Onglet **Behaviors** : `Réservations` → `R1` à `R9`, et les
  domaines Catalogue, Emprunts, Pénalités, Relances. Les tests de R1 (document emprunté,
  document en rayon), R4/R5 (la plus ancienne réservation est servie) et R9 (exemple de la
  spec) sont `CRITICAL`. Les deux zones floues vont avec R1 et R3.
- **Le test qui ment** : `CalculateurPenalitesTest.dix_jours_de_retard_sur_un_livre_coutent_1_40`.
  Sur 6 lancements sans `clean`, il a été exécuté 9 fois : 3 échecs, chacun suivi d'une
  relance verte. Allure le montre avec la marque des relances et son onglet **Retries**.
  Le rapport de surefire, lui, n'affichait que `Tests run: 1` pour sa classe.
- **Pourquoi il échoue** : il tire la catégorie au hasard et attend 1,40 €. Une fois sur
  trois, il tombe sur `ENFANT`, qui ne paie jamais de pénalité. Ce n'est pas un test
  malchanceux, c'est un test faux : sa règle n'est vraie que pour deux catégories sur trois.
- **Pourquoi la CI était verte** : `rerunFailingTestsCount=2` (commit `6d81c9e`) relançait le
  test jusqu'à ce qu'il passe. La CI n'était rouge que si les 3 essais échouaient.
- **Corrigé** : test paramétré sur `ADULTE` et `ETUDIANT` (`@EnumSource`), le cas `ENFANT`
  a déjà son test. `rerunFailingTestsCount` supprimé. Après correction : 45 tests × 5
  lancements, aucun échec, aucune relance.

## MED-402 - Un historique entre deux runs

- `tests-unitaires` (Ubuntu seulement, même si des tests échouent) garde
  `target/allure-results` comme artefact. Le job `rapport-allure`, sur chaque push sur
  `main`, le récupère, installe Allure 2.46.2, lance `allure generate` et publie le
  rapport sur GitHub Pages : https://eseid.github.io/tp-04-mediatheque-correction/
- **Trend** : après trois pushs sur `main`, toujours **un seul point**. Le runner est neuf
  à chaque run, et `allure generate` construit la tendance à partir d'un dossier
  `history/` qu'il cherche dans les résultats : il n'y en avait pas, chaque rapport
  repartait de zéro et remplaçait le précédent sur Pages.
- **Corrigé** : un step récupère le `history/` du rapport publié
  (`${{ steps.pages.outputs.base_url }}/history/`) et le met dans
  `allure-results/history/` avant `allure generate`. Au premier run, rien n'est publié :
  le step continue sans. Ensuite : 2 points, puis 3 points au push suivant.
- Allure est installé dans une version précise (2.46.2), comme Hurl et JMeter au TP 3.
- En passant : `securite-api` était rouge sur `main` dès le départ (alertes ZAP 10063,
  90004 et 10055, en-têtes du TP 3 incomplets). Corrigé dans `ServeurApi.envoyer`.

## MED-403 - Observer l'API avec Prometheus

- `monitoring/prometheus.yml` : cible `mediatheque-api`, `localhost:8080/metrics`, collectée
  toutes les 5 s. Cible `UP` dans **Status → Target health**.
- Charge : `perf/consultation.jmx`, 20 usagers pendant 120 s (environ 100 req/s visées).
  JMeter annonce 29 % d'erreurs : ce sont toutes des **404** (codes de documents tirés au
  hasard, certains n'existent pas), aucune 5xx. L'API n'est pas en cause.

| Mesure | Requête PromQL | Valeur pendant la charge |
|---|---|---|
| Débit | `sum(rate(mediatheque_http_requests_total[1m]))` | 100,2 req/s au plateau (20 usagers × 5 req/s) |
| Taux d'erreurs (5xx) | `sum(rate(mediatheque_http_requests_total{status=~"5.."}[1m])) / sum(rate(mediatheque_http_requests_total[1m])) or vector(0)` | 0 : aucune série 5xx. Sans `or vector(0)`, le résultat est vide au lieu de 0 |
| P95 | `histogram_quantile(0.95, sum by (le) (rate(mediatheque_http_request_duration_seconds_bucket[1m])))` | environ 8 ms (pic de 90 ms au démarrage, Java qui chauffe) |

Les 404 (32 % des requêtes) sont des erreurs du client, pas du serveur :
`sum(rate(mediatheque_http_requests_total{status=~"4.."}[1m])) / sum(rate(mediatheque_http_requests_total[1m]))`
donne 0,32. Dans l'onglet **Graph**, le débit se lit sur le plateau, sans viser le milieu de
la charge.

- **Séries `mediatheque_http_*`** (`count({__name__=~"mediatheque_http.*"})`) : **167 790**
  après une seule charge de 2 minutes, avant correction ; **31** après, et stable d'une
  charge à l'autre. **Status → TSDB status** : l'étiquette `path` avait 11 186 valeurs.
- **Cause** : `path` contenait le chemin complet, code du document compris
  (`/api/documents/L-01234`). Chaque document consulté créait ses séries, multipliées par
  les seaux (`le`) de l'histogramme : 134 232 séries pour `..._bucket` seul. Chaque série ne
  recevait qu'un ou deux échantillons, donc le débit calculé par `rate()` paraissait trop faible.
- **Corrigé** : `ServeurApi.route()` donne le gabarit de la route (`/api/documents/{code}`),
  les chemins inconnus vont sous `autre`. `RouteTest` vérifie qu'aucun identifiant n'entre
  dans l'étiquette.
- Piège Windows : supprimer `data/` pendant que Prometheus tourne la laisse à moitié
  effacée, et Prometheus refuse ensuite de démarrer. Toujours l'arrêter avant.

## MED-404 - Un tableau de bord et une alerte

- **Tableau de bord** « API de la médiathèque » : débit par route, taux d'erreurs 5xx,
  P95 par route (légende `{{path}}`). Construit dans Grafana, exporté en JSON dans
  `monitoring/grafana/dashboards/api-mediatheque.json`, source de données désignée par son
  uid `prometheus`.
- **Alerte** « Recherche lente (P95 > 300 ms) » : P95 de `path="/api/documents"` au-dessus
  de 0,3 s pendant 1 minute, évaluée toutes les 10 s. Pas de donnée : Normal (pas de
  recherche la nuit) ; erreur d'exécution : Error. Exportée en YAML dans
  `monitoring/grafana/provisioning/alerting/recherche-lente.yml`. À corriger après
  l'export : le dossier était vide (`folder: ""`), et l'uid aléatoire a été remplacé.
- **Rechargés depuis le dépôt** : règle et tableau de bord supprimés dans Grafana, puis
  Grafana redémarré. Les deux reviennent, la règle avec la provenance `file`.
- **Régression du TP 3** (branche `regression-tp3`, jamais mergée : `synchronized` et titres
  recalculés) sous `perf/recherche.jmx`, 20 usagers :

| Heure | État de l'alerte | P95 de la recherche | Débit |
|---|---|---|---|
| 14:32 | Pending | 975 ms | 30 req/s |
| 14:33:00 | **Firing** | 975 ms | 30 req/s |
| 14:39:33 (API corrigée, même charge) | Normal | 29 ms | jusqu'à 240 req/s |

- Au redémarrage de l'API corrigée, le P95 a dépassé 300 ms pendant 40 s (démarrage, Java
  qui chauffe) : moins que la minute d'attente, l'alerte n'a pas sonné. C'est le rôle de
  `for: 1m`.
- **Pièges rencontrés** : Grafana lancé depuis `C:\outils` cherche sa configuration au
  mauvais endroit (`$PWD`), il faut le lancer depuis le dépôt. Prometheus arrêté : la
  règle passe en **Error**, et c'est voulu (avec « Normal », la panne passerait inaperçue).
  Charge terminée : la règle repasse en **Normal** faute de données, même avec l'API lente.
  Une alerte qui se tait ne prouve pas que le problème est réglé.
- **Débrief** : avec cette alerte, l'équipe aurait vu la régression du TP 3 une minute
  après la mise en production, au lieu de Nadia le samedi suivant. Le seuil de 300 ms vient
  du contrat (docs/API.md) : la même exigence est testée dans la CI au TP 3 et surveillée en
  production ici.

## MED-405 (bonus) - La matrice de traçabilité

- `scripts/tracabilite.sh` lit les règles dans `docs/SPEC_RESERVATION.md` (lignes
  `- **R1.** ...`), pas recopiées à la main, et les résultats Allure du run avec `jq`
  (étiquette `story`). Une ligne par règle : nombre de tests, réussis, en échec, état.
- Deux steps dans `tests-unitaires` (Ubuntu, même si des tests échouent) : la matrice
  dans le résumé du run (`$GITHUB_STEP_SUMMARY`), et l'artefact `tracabilite`.
- Résultat dans la CI : R1 à R9 ✅, avec 3, 2, 3, 1, 1, 2, 1, 2, 1 tests (le test R4/R5
  compte pour les deux règles). Vérifié en local : une règle sans test sort en
  « ❌ aucun test ».
- **Débrief : qui la lit ?** Ceux qui ne lisent pas le code : Nadia, le chef de projet, un
  auditeur. Ils voient d'un coup d'œil quelle règle métier est testée et tenue. Une règle
  ajoutée à la spec sans test sort en ❌ au run suivant, sans relecture humaine.
