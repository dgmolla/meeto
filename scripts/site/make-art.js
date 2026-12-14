// Writes the landing page's drawn pieces (bee, flowers, clouds, hills) as SVG files in site/img/art, from the same
// palette and drawing code as the App Store frames (scripts/app-store/art.js). Run: node scripts/site/make-art.js
const fs = require('fs'), path = require('path'), vm = require('vm');
const src = fs.readFileSync(path.join(__dirname, '../app-store/art.js'), 'utf8');
const art = vm.runInNewContext(src + '\n({C, bee, flower, cloud, hills})', {});
const out = path.join(__dirname, '../../site/img/art');
fs.mkdirSync(out, { recursive: true });
const svg = s => s.replace('<svg ', '<svg xmlns="http://www.w3.org/2000/svg" ');
const write = (name, s) => fs.writeFileSync(path.join(out, name), svg(s) + '\n');
write('bee.svg', art.bee(200));
['rose', 'lilac', 'butter', 'sky'].forEach((n, i) => write(`flower-${n}.svg`, art.flower(art.C.petals[i], 200)));
write('cloud.svg', art.cloud(220, 0.9));
// One period wide, so the strip repeats across any width without a seam.
// Stretched to the strip it fills, so the tile edges meet.
write('hills.svg', art.hills(300, 1200, 1200).replace('viewBox=', 'preserveAspectRatio="none" viewBox='));
