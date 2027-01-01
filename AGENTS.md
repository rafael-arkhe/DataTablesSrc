# AGENTS.md

Diretrizes operacionais, fronteira upstream MIT e guardrails mecânicos para contribuições no repositório `rafael-arkhe/DataTablesSrc` (branch padrão `master`).

## Fronteira MIT Upstream (`DataTables/DataTablesSrc`)

Este repositório é um fork governado de [`DataTables/DataTablesSrc`](https://github.com/DataTables/DataTablesSrc), licenciado sob a **licença MIT** (`license.txt`, SpryMedia Ltd):

- **Preservação de licença e autoria:** mantenha intactos `license.txt`, `Authors.txt`, cabeçalhos de copyright e referências upstream.
- **Divergência mínima:** evite alterações desnecessárias em código-fonte (`js/`, `css/`, `types/`, `build/`, `test/`, `test-e2e/`), `package.json` ou scripts upstream para facilitar sincronizações futuras com `DataTables/DataTablesSrc`.
- **Política de idioma:** novos arquivos de governança, documentação operacional interna do fork, revisões e descrições de pull requests devem ser redigidos em **português do Brasil (`pt-BR`)**; arquivos e documentação originários do upstream permanecem em inglês para evitar ruído de diff.

## Guardrails Mecânicos e Governança do Guardrail Hub

Este repositório adota o Guardrail Hub centralizado em `rafael-arkhe/arkhe` com verificação fail-closed em pull requests e pushes para `master`:

- **Workflow de CI obrigatório:** `.github/workflows/guardrail-audit.yml` (job `guardrail-audit`), que invoca o workflow reutilizável centralizado fixado por commit SHA completo de 40 caracteres hexadecimais (nunca tags ou branches mutáveis).
- **Portão de Registro Arquitetural Canônico (fail-closed):** `.github/workflows/architecture-registry-guard.yml` (job `canonical-registry-guard`), que invoca o workflow reutilizável canônico de `rafael-arkhe/arkhe-chain` fixado por commit SHA completo de 40 caracteres hexadecimais com `repo: rafael-arkhe/DataTablesSrc` e `registry_ref` imutável, validando a conformidade do repositório com `[repositories.datatables-src]` e `[workspaces."rafael-arkhe/DataTablesSrc"]` (`has_rust_workspace = false`, `solidity_contract_ownership = false`, `cosmwasm_contract_ownership = false`).
- **Pre-commit fixado em SHA-40:** todos os repositórios remotos declarados em `.pre-commit-config.yaml` devem fixar `rev:` em um commit SHA de 40 caracteres hexadecimais (ex.: `pre-commit-hooks` com `end-of-file-fixer`, `trailing-whitespace`, `check-merge-conflict`, `check-yaml` e `check-json`).
- **Template de Pull Request canônico:** `.github/PULL_REQUEST_TEMPLATE.md` deve preservar integralmente o bloco decisório delimitado por `<!-- BEGIN: arkhe-decision-block -->` e `<!-- END: arkhe-decision-block -->`, os 7 itens obrigatórios de reversibilidade e anti-viés e a seção **Revisão Arquitetural de Segurança**.
- **Permissões mínimas em workflows:** todo workflow sob `.github/workflows/` deve declarar `permissions: { contents: read }` no nível superior e bloco `concurrency` explícito sem colisão com workflows reutilizáveis.
- **Integridade de referências:** todo caminho de workflow e identificador de job citado neste `AGENTS.md` deve existir de fato em `.github/workflows/`. Não deixe marcadores de conflito de merge nem chaves duplicadas em YAML.

## Fluxo de Trabalho para Agentes e Contribuidores

1. **Contrato antes da implementação:** altere ou estabeleça contratos, templates e documentação normativa antes dos arquivos de implementação/automação sempre que houver mudança estrutural.
2. **Escopo mínimo e reversível:** restrinja o diff ao escopo exato da tarefa, sem arquivos órfãos nem modificações fora do domínio.
3. **Verificação local antes do PR:** valide `.pre-commit-config.yaml`, `AGENTS.md`, `.github/PULL_REQUEST_TEMPLATE.md`, `.github/workflows/guardrail-audit.yml` e `.github/workflows/architecture-registry-guard.yml` executando `audit_guardrails.py` do Guardrail Hub (ou `pre-commit run --all-files`) antes de abrir pull request.
4. **Build e testes upstream (quando houver mudança de código JS/TS/CSS):** utilize os scripts existentes em `package.json` (`npm run build-debug`, `npm run build`, `npm test`) sem quebrar a compatibilidade upstream.
