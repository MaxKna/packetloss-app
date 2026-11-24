// Inhalts-Versionierung. Unabhängig von der App-Version: Inhalte können ohne App-Update erscheinen.
//   node tools/content-version.js show
//   node tools/content-version.js bump [--deps=datei.json …]
//     erhöht die Manifest-Version und die Version jedes Pakets, das sich seit dem letzten
//     Tag content-vN geändert hat. Läuft auf einem Branch, nicht auf main. Nach dem Merge
//     des Pull Requests veröffentlicht der Workflow „Release“ die Pakete.
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const root = path.join(__dirname, '..');
const dir = path.resolve(require('./content-dir.js')(root));
const rel = f => path.relative(root, path.join(dir, f));
const git = (...a) => execFileSync('git', a, { cwd: root, encoding: 'utf8' }).trim();
const read = f => JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
const write = (f, o) => fs.writeFileSync(path.join(dir, f), JSON.stringify(o, null, 1));

const manifest = read('manifest.json');
const cmd = process.argv[2] || 'show';

if (cmd === 'show') {
  console.log(`inhalte v${manifest.version} (format ${manifest.format})`);
  for (const p of manifest.packs) console.log(`  ${p.section.padEnd(8)} v${p.version}`);
  process.exit(0);
}
if (cmd !== 'bump') { console.error('Aufruf: node tools/content-version.js show | bump'); process.exit(1); }

if (manifest.sample === true) { console.error('Beispielpakete haben keine Releases; ihre Version bei Bedarf von Hand erhöhen.'); process.exit(1); }
if (git('branch', '--show-current') === 'main') { console.error('Nicht auf main: erst einen Branch anlegen (git switch -c content/…).'); process.exit(1); }
// Höchstes vergebenes Tag, auch wenn es nur auf main liegt (der Branch kann dahinter sein)
try { git('fetch', '-q', '--tags', 'origin'); } catch { console.error('Hinweis: Tags konnten nicht geholt werden, prüfe lokal.'); }
const last = git('tag', '-l', 'content-v*', '--sort=-v:refname').split('\n')[0] || '';
if (last) {
  let reachable = '';
  try { reachable = git('describe', '--tags', '--abbrev=0', '--match', 'content-v*'); } catch {}
  if (reachable !== last) { console.error(`Branch ist hinter main (${last} fehlt hier). Erst auf main rebasen.`); process.exit(1); }
}
const changed = f => !last || git('diff', '--name-only', last, '--', rel(f)) !== '';

const packsChanged = manifest.packs.filter(p => changed(p.file));
if (last && !packsChanged.length && !changed('manifest.json')) { console.log(`Keine Änderungen seit ${last}.`); process.exit(0); }

// Schon in diesem Branch erhöht? Dann nicht doppelt zählen.
const tagged = last ? JSON.parse(git('show', `${last}:${rel('manifest.json')}`)) : { version: 0, packs: [] };
const taggedPack = s => (tagged.packs.find(p => p.section === s) || { version: 0 }).version;
if (manifest.version <= tagged.version) manifest.version = tagged.version + 1;
for (const p of packsChanged) {
  if (p.version > taggedPack(p.section)) continue;
  const pack = read(p.file);
  pack.version = taggedPack(p.section) + 1;
  p.version = pack.version;
  write(p.file, pack);
}
write('manifest.json', manifest);

execFileSync(process.execPath, [path.join(__dirname, 'validate-content.js'), dir, ...process.argv.filter(a => a.startsWith('--deps='))], { stdio: 'inherit' });
console.log(`Inhalte v${manifest.version}` + (packsChanged.length ? ` (${packsChanged.map(p => `${p.section} v${p.version}`).join(', ')})` : '') + ' gesetzt. Committen, pushen und PR öffnen.');
