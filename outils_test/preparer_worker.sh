#!/bin/sh
# Prépare une COPIE du relais pour les tests, branchée sur les faux services locaux
# (faux Claude, faux Resend, fausse Google Sheet). Le vrai dossier worker/ n'est pas modifié.
#   sh outils_test/preparer_worker.sh <dossier de destination> [durée du lien en secondes]
set -e
DEST="$1"; DUREE="${2:-900}"
rm -rf "$DEST"; mkdir -p "$DEST"
cp -r "$(dirname "$0")/../worker/src" "$(dirname "$0")/../worker/wrangler.toml" "$DEST/"
sed -i "s#https://api.anthropic.com/v1/messages#http://127.0.0.1:8799/v1/messages#" "$DEST/src/index.js"
sed -i "s#https://api.resend.com/emails#http://127.0.0.1:8798/emails#" "$DEST/src/pages.js"
# Durée de vie du lien « mot de passe oublié » (raccourcie pour tester l'expiration).
sed -i "s#^export const DUREE_LIEN = 15 \* 60;#export const DUREE_LIEN = $DUREE;#" "$DEST/src/comptes.js"
grep -q "DUREE_LIEN = $DUREE;" "$DEST/src/comptes.js"
# Les tests font beaucoup de demandes depuis la même machine : on desserre ce frein-là.
sed -i "s#^const DEMANDES_PAR_IP = 40;#const DEMANDES_PAR_IP = 80;#" "$DEST/src/comptes.js"
grep -q "DEMANDES_PAR_IP = 80;" "$DEST/src/comptes.js"
# Faux secrets : adresses d'exemple, aucune vraie clé.
cat > "$DEST/.dev.vars" <<EOF
CODE_ACCES=test
CODES={"code-papa":"seb"}
ANTHROPIC_API_KEY=x
RESEND_API_KEY=fausse-cle
SHEET_URL=http://127.0.0.1:8798/exec
ADRESSES_AUTORISEES=Nanon.Test@Example.com=nanon, papa@example.com=seb; mamie@example.com
ADMINISTRATEUR=Papa@Example.com
EOF
