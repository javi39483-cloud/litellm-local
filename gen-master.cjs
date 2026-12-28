// Genera LITELLM_MASTER_KEY si falta en .env.keys. Nunca imprime el valor.
const fs = require('fs');
const crypto = require('crypto');
const p = '.env.keys';
let txt = fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : '';
if (/^LITELLM_MASTER_KEY=/m.test(txt)) { console.log('master key ya existe en .env.keys'); process.exit(0); }
const key = 'sk-litellm-' + crypto.randomBytes(24).toString('hex');
if (txt && !txt.endsWith('\n')) txt += '\n';
txt += `LITELLM_MASTER_KEY=${key}\n`;
fs.writeFileSync(p, txt, { mode: 0o600 });
console.log('master key generada y guardada en .env.keys (valor no mostrado)');
