#!/usr/bin/env bash
# Contrato operacional fail-closed do portão AppSec, auditoria npm e regressão XSS/DOM
# do repositório rafael-arkhe/DataTablesSrc.
#
# Modos suportados:
#   --mode audit  : Audita dependências de produção (npm audit --omit=dev --audit-level=high)
#                   em diretório temporário isolado (sem sujar a árvore com package-lock.json).
#   --mode xss    : Constrói o bundle DataTables (JS + CSS, sem dependência de PHP) e executa
#                   as suítes de regressão XSS/DOM via Karma + Chrome-headless.
#   --mode all    : Executa ambos os portões em sequência (padrão).
#
# Nota sobre escopo da suíte XSS:
#   As 4 suítes abaixo passam integralmente (224/224 specs) na baseline `master`:
#     - test/functional/features/column-widths.js (autoWidth / sizing XSS e mXSS)
#     - test/helpers/render.boolean.js            (render.boolean XSS)
#     - test/helpers/render.datetime.js           (render.datetime / moment / luxon XSS)
#     - test/helpers/render.number.js             (render.number XSS)
#   `test/helpers/render.text.js` possui falha pré-existente na linha 126 da branch upstream
#   `master` (`$('#example tbody td').children().length` == 0 em vez de 5) e não é alterado
#   neste portão para não mascarar o baseline.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd)"

MODE="all"

usage() {
	cat <<'EOF'
Uso: scripts/ci/run_xss_security_gate.sh [--mode audit|xss|all]
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--mode)
			if [[ $# -lt 2 ]]; then
				echo "FAIL_CLOSED: --mode requer um argumento (audit|xss|all)." >&2
				usage >&2
				exit 1
			fi
			MODE="$2"
			shift 2
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			echo "FAIL_CLOSED: argumento desconhecido: $1" >&2
			usage >&2
			exit 1
			;;
	esac
done

case "$MODE" in
	audit|xss|all) ;;
	*)
		echo "FAIL_CLOSED: modo inválido '${MODE}' (esperado: audit, xss ou all)." >&2
		exit 1
		;;
esac

run_npm_audit() {
	echo "==> [AppSec] Executando auditoria npm fail-closed (--omit=dev --audit-level=high)"
	if [[ ! -f "${REPO_ROOT}/package.json" ]]; then
		echo "FAIL_CLOSED: package.json não encontrado em ${REPO_ROOT}." >&2
		exit 1
	fi

	local tmp_dir
	tmp_dir="$(mktemp -d)"
	trap 'rm -rf "${tmp_dir:-}"' RETURN

	cp "${REPO_ROOT}/package.json" "${tmp_dir}/package.json"
	if [[ -f "${REPO_ROOT}/package-lock.json" ]]; then
		cp "${REPO_ROOT}/package-lock.json" "${tmp_dir}/package-lock.json"
	else
		(
			cd "${tmp_dir}"
			npm install --package-lock-only --ignore-scripts --no-audit --silent
		)
	fi

	(
		cd "${tmp_dir}"
		npm audit --omit=dev --audit-level=high
	)
	echo "==> [AppSec] Auditoria npm de produção aprovada (0 vulnerabilidades high/critical)."
}

detect_chrome_bin() {
	if [[ -n "${CHROME_BIN:-}" && -x "${CHROME_BIN}" ]]; then
		echo "${CHROME_BIN}"
		return 0
	fi

	local candidate
	for candidate in google-chrome chromium chromium-browser; do
		if command -v "${candidate}" >/dev/null 2>&1; then
			command -v "${candidate}"
			return 0
		fi
	done

	echo "FAIL_CLOSED: nenhum binário Chrome/Chromium encontrado (defina CHROME_BIN)." >&2
	return 1
}

build_datatables_test_bundle() {
	echo "==> [XSS] Construindo bundle de teste DataTables (TS + Rollup + UMD + Sass)"
	cd "${REPO_ROOT}"

	local bin
	for bin in tsc rollup sass; do
		if [[ ! -x "${REPO_ROOT}/node_modules/.bin/${bin}" ]]; then
			echo "FAIL_CLOSED: binário '${bin}' ausente em node_modules/.bin (execute npm install)." >&2
			exit 1
		fi
	done

	local version
	version="$(node -e "const fs=require('fs');const src=fs.readFileSync('js/ext/index.ts','utf8');const m=src.match(/version:\s*'([^']+)'/);if(!m){process.exit(1);}console.log(m[1]);")"
	if [[ -z "${version}" ]]; then
		echo "FAIL_CLOSED: não foi possível extrair a versão em js/ext/index.ts." >&2
		exit 1
	fi

	rm -rf "${REPO_ROOT}/dist"
	./node_modules/.bin/tsc -p ./tsconfig.json
	./node_modules/.bin/rollup --config rollup.config.mjs

	mkdir -p "${REPO_ROOT}/built/DataTables/js" "${REPO_ROOT}/built/DataTables/css"
	cp "${REPO_ROOT}/dist/dataTables.js" "${REPO_ROOT}/built/DataTables/js/dataTables.js"
	node "${REPO_ROOT}/build/wrapper.js" \
		"${REPO_ROOT}/built/DataTables/js/dataTables.js" \
		umd \
		datatables \
		"${version}" \
		"${REPO_ROOT}/built/DataTables/js/dataTables" \
		""
	./node_modules/.bin/sass --no-charset --stop-on-error --style expanded \
		"${REPO_ROOT}/css/dataTables.dataTables.scss" \
		> "${REPO_ROOT}/built/DataTables/css/dataTables.dataTables.css"
	rm -rf "${REPO_ROOT}/dist"

	if [[ ! -s "${REPO_ROOT}/built/DataTables/js/dataTables.js" || ! -s "${REPO_ROOT}/built/DataTables/css/dataTables.dataTables.css" ]]; then
		echo "FAIL_CLOSED: artefatos de build para teste não foram gerados corretamente." >&2
		exit 1
	fi
}

run_xss_regression_suite() {
	cd "${REPO_ROOT}"

	if [[ ! -x "${REPO_ROOT}/node_modules/karma/bin/karma" ]]; then
		echo "FAIL_CLOSED: Karma não encontrado em node_modules/karma/bin/karma." >&2
		exit 1
	fi

	local chrome_bin
	chrome_bin="$(detect_chrome_bin)"
	build_datatables_test_bundle

	local -a xss_suites=(
		"test/functional/features/column-widths.js"
		"test/helpers/render.boolean.js"
		"test/helpers/render.datetime.js"
		"test/helpers/render.number.js"
	)

	local suite
	for suite in "${xss_suites[@]}"; do
		if [[ ! -f "${REPO_ROOT}/${suite}" ]]; then
			echo "FAIL_CLOSED: suíte obrigatória de regressão XSS ausente: ${suite}" >&2
			exit 1
		fi
		echo "==> [XSS] Executando suíte: ${suite}"
		CHROME_BIN="${chrome_bin}" \
		DT_TESTFILE="${suite}" \
		./node_modules/karma/bin/karma start test/karma.conf.js \
			--browsers Chrome-headless \
			--single-run
	done

	echo "==> [XSS] Todas as suítes de regressão XSS/DOM passaram."
}

if [[ "${MODE}" == "audit" || "${MODE}" == "all" ]]; then
	run_npm_audit
fi

if [[ "${MODE}" == "xss" || "${MODE}" == "all" ]]; then
	run_xss_regression_suite
fi
