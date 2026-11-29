// Baut ein veröffentlichbares Inhaltspaket, ohne Zielangabe nach dist/content/<id der Quelle>.
// - prüft die Inhalte mit validate-content.js
// - schreibt sha256 und Größe jedes Pakets ins Manifest (die App prüft beides beim Download)
// - verlangt eine höhere Manifest-Version als die bisher veröffentlichte
// - verhindert, dass Atom- oder Varianten-IDs verschwinden (der Lernstand hängt an ihnen)
// - lehnt Entwürfe ab (status "draft")
// - signiert das Manifest (manifest.json.sig, Ed25519), wenn ein Schlüssel angegeben ist
// Aufruf: node tools/publish-content.js [quelle] [ziel] [--baseline] [--deps=datei.json …] [--sign=datei.pem]
//   --baseline: einen früheren Stand nur ablegen (ohne Prüfung), als Vergleichsbasis für den nächsten Aufruf
//   --sign:     privater Schlüssel aus tools/content-key.js; alternativ der PEM-Text in der Umgebung CONTENT_SIGNING_PRIVATE_KEY (CI)
//               Ohne Schlüssel bleibt das Manifest unsigniert, das lädt nur eine Debug-App ohne CONTENT_SIGNING_KEY.
const fs = require('fs'), path = require('path'), crypto = require('crypto'), { execFileSync } = require('child_process');
const root = path.join(__dirname, '..');
const args = process.argv.slice(2).filter(a => !a.startsWith('--'));
const baseline = process.argv.includes('--baseline');
const src = path.resolve(args[0] || require('./content-dir.js')(root));
// Exit-Codes: 1 = Inhalte fehlerhaft oder IDs verschwunden, 2 = nur die Version ist nicht erhöht
const fail = (msg, code = 1) => { console.error('fehler  ' + msg); process.exit(code); };

// Schlüssel vor allem anderen laden, damit ein falscher Pfad nicht erst nach der Prüfung auffällt
const signArg = process.argv.find(a => a.startsWith('--sign='));
let signingKey = null;
if (signArg || process.env.CONTENT_SIGNING_PRIVATE_KEY) {
  try { signingKey = crypto.createPrivateKey(signArg ? fs.readFileSync(signArg.slice(7)) : process.env.CONTENT_SIGNING_PRIVATE_KEY); }
  catch { fail('Signaturschlüssel nicht lesbar'); }
  if (signingKey.asymmetricKeyType !== 'ed25519') fail('Signaturschlüssel ist kein Ed25519-Schlüssel');
}

if (!baseline) {
  try { execFileSync(process.execPath, [path.join(__dirname, 'validate-content.js'), src, '--release', ...process.argv.filter(a => a.startsWith('--deps='))], { stdio: 'inherit' }); }
  catch { fail('Validierung fehlgeschlagen, nichts veröffentlicht'); }
}

const manifest = JSON.parse(fs.readFileSync(path.join(src, 'manifest.json'), 'utf8'));
if (manifest.sample === true) fail('Beispielpakete werden nicht veröffentlicht');
if (!args[1] && !/^[a-z0-9]+(-[a-z0-9]+)*$/.test(manifest.id || '')) fail('Ohne Ziel braucht das Manifest eine gültige id');
const out = path.resolve(args[1] || path.join(root, 'dist/content', manifest.id));
// Bis App 0.3 lag der veröffentlichte Stand flach in dist/content. Ohne ihn fehlte die Vergleichsbasis.
const flat = path.join(root, 'dist/content/manifest.json');
if (!args[1] && fs.existsSync(flat)) {
  let flatId;
  try { flatId = JSON.parse(fs.readFileSync(flat, 'utf8')).id; } catch { fail('dist/content/manifest.json ist nicht lesbar'); }
  if (flatId === manifest.id) fail(`In dist/content liegt noch ein flacher Stand von ${manifest.id}. Nach dist/content/${manifest.id} verschieben, dann erneut aufrufen.`);
}
const atomIds = dir => {
  const m = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
  const ids = new Set(), variants = new Set();
  for (const p of m.packs) {
    const f = path.join(dir, p.file);
    if (!fs.existsSync(f)) continue;
    for (const a of JSON.parse(fs.readFileSync(f, 'utf8')).atoms) {
      ids.add(a.id);
      (a.variants || []).forEach(v => variants.add(`${a.id}/${v.id}`));   // Format 1 hatte keine Varianten-IDs
    }
  }
  return { version: m.version, ids, variants };
};

const prevPath = path.join(out, 'manifest.json');
let versionNotBumped = null;   // erst nach den ID-Prüfungen melden, die sind wichtiger
if (!baseline && fs.existsSync(prevPath)) {
  const prev = atomIds(out), next = atomIds(src);
  if (manifest.version <= prev.version) versionNotBumped = `Manifest-Version ${manifest.version} muss größer sein als die veröffentlichte ${prev.version}`;
  const gone = [...prev.ids].filter(id => !next.ids.has(id));
  if (gone.length) fail(`Atom-IDs würden verschwinden: ${gone.join(', ')}. Atome nie löschen, höchstens aus Lektionen nehmen.`);
  const goneV = [...prev.variants].filter(id => !next.variants.has(id));
  if (goneV.length) fail(`Varianten-IDs würden verschwinden: ${goneV.join(', ')}. Der Lernverlauf verweist auf sie; Varianten höchstens umformulieren.`);
  if (versionNotBumped) fail(versionNotBumped, 2);
}

const tmp = out + '.tmp';
fs.rmSync(tmp, { recursive: true, force: true });
fs.mkdirSync(tmp, { recursive: true });
for (const p of manifest.packs) {
  const data = fs.readFileSync(path.join(src, p.file));
  p.sha256 = crypto.createHash('sha256').update(data).digest('hex');
  p.bytes = data.length;
  fs.writeFileSync(path.join(tmp, p.file), data);
}
manifest.published = new Date().toISOString();
const manifestData = Buffer.from(JSON.stringify(manifest, null, 1));
fs.writeFileSync(path.join(tmp, 'manifest.json'), manifestData);
// Die App prüft genau diese Bytes; manifest.json danach nicht mehr anfassen
if (signingKey) fs.writeFileSync(path.join(tmp, 'manifest.json.sig'), crypto.sign(null, manifestData, signingKey).toString('base64') + '\n');
fs.rmSync(out, { recursive: true, force: true });
fs.renameSync(tmp, out);
console.log(`veröffentlicht: version ${manifest.version}, ${manifest.packs.length} pakete${signingKey ? ', signiert' : ''} → ${path.relative(root, out)}`);
if (!signingKey) console.warn('warnung unsigniert: eine App mit CONTENT_SIGNING_KEY lädt diesen Stand nicht');
