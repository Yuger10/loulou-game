<!-- Règle : playbook cothon 5.5. Quoi, Pourquoi, Preuves et À regarder : 20 lignes au plus, lisibles sans ouvrir le diff, sans jargon d'outil non expliqué. -->
## Quoi
<!-- 1 à 3 lignes : ce qui change, du point de vue de l'utilisateur ou du projet. -->

## Pourquoi
<!-- 1 à 2 lignes : le problème ou la décision, avec le lien (spec, issue, ADR). -->

## Preuves
<!-- Puces « commande ou vérification → résultat », captures pour l'UI. L'humain relit les preuves avant le diff.
     Ici : `bun run verify` (check + holdout) et sa graine ; captures en vue téléphone si l'interface change ; version (`bun run release patch|track`) si livraison. -->

## À regarder
<!-- Ce qui demande l'humain : risques, décisions à prendre, actions pour les projets, ce qui n'a pas été vérifié. « Rien » si rien. -->

## Pour l'IA
<!-- Facultatif, toujours en dernier ; supprime-la si elle est vide. Détails pour un agent qui reprend ou relit : fichiers, résumé du run (coût, durée, tours), décisions prises seul, écarts au plan, commandes de reprise. -->

<!-- PR écrite par un agent : garder la ligne ci-dessous (métriques, cothon 0.3.0-2). Correctif : titre en « fix: ». -->
agent-generated: true

Pas de merge sans ordre explicite d'Amrou.
