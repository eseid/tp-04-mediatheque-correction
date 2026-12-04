#!/usr/bin/env bash
# MED-405 : matrice de traçabilité règle -> tests -> résultat, en Markdown.
# Les règles sont lues dans la spécification (lignes « - **R1.** ... »), pas recopiées à la
# main : une règle ajoutée à la spec apparaît, même sans test. Les tests viennent des
# résultats Allure du run (étiquette « story », posée par @Story en MED-401).
#   scripts/tracabilite.sh docs/SPEC_RESERVATION.md target/allure-results > TRACABILITE.md
set -euo pipefail
spec="$1"
resultats="$2"

echo "# Traçabilité des réservations"
echo
echo "Règles lues dans \`$spec\`, résultats des tests de ce run."
echo
echo "| Règle | Tests | Réussis | En échec | État |"
echo "|---|---|---|---|---|"

# Une ligne par couple (règle, test) : « R4 passed ». Un test qui couvre deux règles
# (@Story("R4") et @Story("R5")) compte pour chacune.
lignes=$(jq -r '. as $test | .labels[] | select(.name == "story") | "\(.value) \($test.status)"' \
  "$resultats"/*-result.json)

for regle in $(grep -oE '^- \*\*R[0-9]+\.\*\*' "$spec" | grep -oE 'R[0-9]+'); do
  total=$(grep -c "^$regle " <<< "$lignes" || true)
  reussis=$(grep -c "^$regle passed$" <<< "$lignes" || true)
  echecs=$((total - reussis))
  if [ "$total" -eq 0 ]; then
    etat="❌ aucun test"
  elif [ "$echecs" -gt 0 ]; then
    etat="🔴 en échec"
  else
    etat="✅"
  fi
  echo "| $regle | $total | $reussis | $echecs | $etat |"
done
