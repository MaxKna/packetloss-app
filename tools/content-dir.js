// Ordner der Paketquelle, wenn keiner angegeben ist: $CONTENT_DIR, sonst content/ (Inhalts-Repos),
// sonst das Beispielpaket (App-Repo).
const fs = require('fs'), path = require('path');
module.exports = root => process.env.CONTENT_DIR
  || ['content', 'Kernel/Resources/Content.bundle/sample'].map(d => path.join(root, d)).find(d => fs.existsSync(path.join(d, 'manifest.json')))
  || path.join(root, 'content');
