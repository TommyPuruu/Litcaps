# Impostazioni comuni agli script: quelle della singola macchina stanno in local.env (fuori da git).
[[ -f local.env ]] && source local.env
if [[ -n "${DEVELOPER_DIR:-}" ]]; then
  [[ -d "$DEVELOPER_DIR" ]] || { echo "Xcode non trovato in: $DEVELOPER_DIR (vedi local.env)" >&2; exit 1; }
  export DEVELOPER_DIR
fi
# Tutto ciò che è temporaneo resta nella cartella del progetto
mkdir -p build.noindex/tmp; export TMPDIR="$PWD/build.noindex/tmp/"
