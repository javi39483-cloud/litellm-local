// Recon + export: lee keys de FreeLLMAPI (AES-256-GCM), imprime SOLO metadatos
// seguros (plataforma, base_url, longitud) y escribe .env.keys para LiteLLM.
// Nunca imprime valores de claves.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const D = require('C:/Users/Compras Publicas/freellmapi/node_modules/better-sqlite3');

const FL = 'C:/Users/Compras Publicas/freellmapi';
const DBPATH = path.join(FL, 'server/data/freeapi.db');

// 1) clave de cifrado: env .env > fichero .encryption-key junto a la DB
function loadKeyHex() {
  const envPath = path.join(FL, '.env');
  if (fs.existsSync(envPath)) {
    for (const line of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
      const m = line.match(/^\s*ENCRYPTION_KEY\s*=\s*(\S+)\s*$/);
      if (m && /^[0-9a-fA-F]{64}$/.test(m[1])) return m[1];
    }
  }
  const keyFile = path.join(path.dirname(DBPATH), '.encryption-key');
  if (fs.existsSync(keyFile)) return fs.readFileSync(keyFile, 'utf8').trim();
  throw new Error('No ENCRYPTION_KEY valida ni .encryption-key');
}
const KEY = Buffer.from(loadKeyHex(), 'hex');
function decrypt(enc, ivHex, tagHex) {
  const d = crypto.createDecipheriv('aes-256-gcm', KEY, Buffer.from(ivHex, 'hex'), { authTagLength: 16 });
  d.setAuthTag(Buffer.from(tagHex, 'hex'));
  return d.update(enc, 'hex', 'utf8') + d.final('utf8');
}

const db = new D(DBPATH, { readonly: true });
const keys = db.prepare('SELECT id, platform, status, enabled, base_url, encrypted_key, iv, auth_tag FROM api_keys ORDER BY platform').all();
console.log('=== KEYS (metadatos seguros) ===');
const envLines = [];
const usable = [];
for (const k of keys) {
  let ok = false, len = 0, plain = '';
  try { plain = decrypt(k.encrypted_key, k.iv, k.auth_tag); ok = true; len = plain.length; } catch (e) { /* noop */ }
  console.log(`${k.platform}: status=${k.status} enabled=${k.enabled} decrypt=${ok} keylen=${len} base=${k.base_url || '(default)'}`);
  if (ok && k.enabled === 1) {
    const envName = k.platform.toUpperCase().replace(/[^A-Z0-9]/g, '') + '_API_KEY';
    envLines.push(`${envName}=${plain}`);
    usable.push({ platform: k.platform, envName, base_url: k.base_url || '' });
  }
}

console.log('\n=== MODELOS habilitados por plataforma sana (top inteligencia) ===');
const platList = usable.map(u => u.platform);
for (const p of platList) {
  const rows = db.prepare('SELECT model_id, intelligence_rank, supports_tools, supports_vision FROM models WHERE platform=? AND enabled=1 ORDER BY intelligence_rank ASC LIMIT 6').all(p);
  console.log(`\n[${p}]`);
  rows.forEach(r => console.log(`  ${r.model_id} (rank=${r.intelligence_rank} tools=${r.supports_tools} vision=${r.supports_vision})`));
}
db.close();

const out = process.argv[2];
if (out && envLines.length) {
  fs.writeFileSync(out, envLines.join('\n') + '\n', { mode: 0o600 });
  console.log(`\nEscritas ${envLines.length} claves en ${out} (valores NO mostrados)`);
}
