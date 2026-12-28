# LiteLLM local (:4000)

Proxy LiteLLM local que expone dos grupos de modelos para OpenCode:

- `auto` — OVH keyless (Qwen3.8/3.6-27B) + Kilo Gateway `:free` vía shim local `:4001`
- `auto-fast` — Kilo primero (`order: 1`) y OVH (`order: 2`); OVH anónimo rechaza
  prompts >1000 caracteres, por eso no va primero en sesiones de chat.
  Con fallback `auto-fast -> auto` ante 429/errores.

## Uso

```powershell
# Requiere el venv con litellm[proxy] en .venv\Scripts
powershell -ExecutionPolicy Bypass -File .\litellm-start.ps1          # arrancar
powershell -ExecutionPolicy Bypass -File .\litellm-start.ps1 -Stop   # parar
powershell -ExecutionPolicy Bypass -File .\litellm-start.ps1 -Status # estado + modelos
```

Requiere `.env.keys` local (no versionado) con `LITELLM_MASTER_KEY` como mínimo;
`gen-master.cjs` la genera si falta. `litellm-start.ps1` la carga en el proceso.

## Notas

- OVH keyless: ~2 req/min por IP/modelo. Con key OVH real (`OVHCLOUD_API_KEY`) sube a 400/min.
- El shim `kilo-shim.py` (:4001) reenvía al gateway de Kilo sin cabecera
  `Authorization` (el gateway anónimo rechaza cualquier Bearer).
