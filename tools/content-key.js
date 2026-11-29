// Ed25519-Schlüssel für die Signatur veröffentlichter Manifeste (manifest.json.sig).
//   node tools/content-key.js new <datei.pem>            neues Schlüsselpaar; der private Schlüssel landet in der Datei
//   node tools/content-key.js pub <datei.pem>            öffentlichen Schlüssel ausgeben (für CONTENT_SIGNING_KEY)
//   node tools/content-key.js verify <ordner> <schlüssel>  prüft <ordner>/manifest.json gegen manifest.json.sig
// Den privaten Schlüssel nie einchecken. Der öffentliche (Base64, 32 Byte) gehört in die Build-Einstellung CONTENT_SIGNING_KEY.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const fail = msg => { console.error('fehler  ' + msg); process.exit(1); };

const publicRaw = key => Buffer.from(crypto.createPublicKey(key).export({ format: 'jwk' }).x, 'base64url').toString('base64');

const loadPrivate = file => {
  let key;
  try { key = crypto.createPrivateKey(fs.readFileSync(file)); } catch { fail(`${file} ist kein lesbarer privater Schlüssel`); }
  if (key.asymmetricKeyType !== 'ed25519') fail(`${file} ist kein Ed25519-Schlüssel`);
  return key;
};

const [cmd, a, b] = process.argv.slice(2);
if (cmd === 'new' && a) {
  if (fs.existsSync(a)) fail(`${a} gibt es schon, nicht überschrieben`);
  const { privateKey } = crypto.generateKeyPairSync('ed25519');
  fs.writeFileSync(a, privateKey.export({ format: 'pem', type: 'pkcs8' }), { mode: 0o600, flag: 'wx' });
  console.log(`privater Schlüssel: ${a} (nicht einchecken)`);
  console.log(`CONTENT_SIGNING_KEY = ${publicRaw(privateKey)}`);
} else if (cmd === 'pub' && a) {
  console.log(publicRaw(loadPrivate(a)));
} else if (cmd === 'verify' && a && b) {
  const raw = Buffer.from(b, 'base64');
  if (raw.length !== 32) fail('öffentlicher Schlüssel muss 32 Byte (Base64) sein');
  const key = crypto.createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: raw.toString('base64url') }, format: 'jwk' });
  const manifest = fs.readFileSync(path.join(a, 'manifest.json'));
  let sig;
  try { sig = Buffer.from(fs.readFileSync(path.join(a, 'manifest.json.sig'), 'utf8').trim(), 'base64'); } catch { fail('manifest.json.sig fehlt'); }
  if (!crypto.verify(null, manifest, key, sig)) fail('Signatur ungültig');
  console.log('Signatur gültig');
} else {
  console.error('Aufruf: node tools/content-key.js new|pub <datei.pem> | verify <ordner> <schlüssel>');
  process.exit(2);
}
