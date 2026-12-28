// Fusiona el proveedor LiteLLM en la config global de OpenCode (aditivo, con backup).
// Solo imprime claves de nivel superior y confirmacion; jamas valores secretos.
const fs = require('fs');
const path = require('path');

const CFG = 'C:/Users/Compras Publicas/.config/opencode/opencode.json';
const raw = fs.readFileSync(CFG, 'utf8');
const cfg = JSON.parse(raw);
console.log('claves nivel superior:', Object.keys(cfg).join(', '));

const stamp = new Date().toISOString().replace(/[-:T]/g, '').slice(0, 14);
const bak = CFG + '.bak-litellm-' + stamp;
fs.copyFileSync(CFG, bak);
console.log('backup:', path.basename(bak));

if (!cfg.providers || typeof cfg.providers !== 'object') cfg.providers = {};
cfg.providers.litellm = {
  name: 'LiteLLM (local)',
  env: ['LITELLM_MASTER_KEY'],
  package: '@opencode/ai/providers/openai-compatible',
  settings: {
    baseURL: 'http://localhost:4000/v1',
    apiKey: '{env:LITELLM_MASTER_KEY}',
  },
  models: {
    auto: { name: 'LiteLLM Auto (router)' },
    'auto-fast': { name: 'LiteLLM Auto-Fast (OVH)' },
  },
};
fs.writeFileSync(CFG, JSON.stringify(cfg, null, 2) + '\n');
// Verificar que sigue siendo JSON valido y que freellmapi sigue presente
const again = JSON.parse(fs.readFileSync(CFG, 'utf8'));
console.log('OK fusionado. providers ahora:', Object.keys(again.providers).join(', '));
