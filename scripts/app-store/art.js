// Palette and drawn pieces (bee, flower, cloud, hills) for the App Store frames, matching the app's Art.swift.
const C = {
  cream:'#fbf4e2', paper:'#fffaf0', ink:'#2b2a1f', muted:'#5d5642', green:'#2a7d3f', greenEdge:'#1b5a2b',
  greenSoft:'#d6efc2', butter:'#f7cf5a', sky:'#bfe4f5', honey:'#fff0c2', honeyEdge:'#e0ac3a', tileEdge:'#d8c99a',
  orange:'#f2a65a', skyTop:'#dee6f2', skyLow:'#e6f2db', hillFar:'#bfe3a3', hillMid:'#9ed180', hillNear:'#80c46b',
  hillLight:'#e0f5bd', leaf:'#6dba63', leafDark:'#409952', stone:'#f2e0ad', stoneDone:'#fad685', stoneEdge:'#ccba7d',
  soil:'#d1a370', soilDark:'#a87a4d', pillEdge:'#e6d6ad', sunGlow:'#fff5bf',
  petals:['#f28c82','#c7b5f0','#f7cf59','#9ed4ed']
};
let _uid = 0; const uid = p => p + (++_uid);

// The guide bee from PR 9: round butter body with clipped stripes, leaf wings, antennae, blush, smile.
function bee(size = 52, extra = '') {
  const g = uid('bg'), w = uid('bw'), c = uid('bc');
  return `<svg class="bee" ${extra} width="${size}" height="${size}" viewBox="0 0 100 100" aria-label="the guide bee">
  <defs><linearGradient id="${g}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe380"/><stop offset="1" stop-color="${C.butter}"/></linearGradient>
  <linearGradient id="${w}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".95"/><stop offset="1" stop-color="#cceaf9" stop-opacity=".75"/></linearGradient>
  <clipPath id="${c}"><ellipse cx="50" cy="56" rx="42" ry="35"/></clipPath></defs>
  <ellipse cx="50" cy="96" rx="24" ry="3.2" fill="#000" opacity=".12"/>
  <path d="M38 34 C22 30 14 8 26 4 C36 2 42 20 38 34Z" fill="url(#${w})" stroke="#fff" stroke-width="1.4"/>
  <path d="M62 34 C78 30 86 8 74 4 C64 2 58 20 62 34Z" fill="url(#${w})" stroke="#fff" stroke-width="1.4"/>
  <path d="M42 24 Q40 14 31 10" stroke="${C.ink}" stroke-opacity=".8" stroke-width="3" fill="none" stroke-linecap="round"/><circle cx="31" cy="10" r="3.2" fill="${C.ink}"/>
  <path d="M58 24 Q60 14 69 10" stroke="${C.ink}" stroke-opacity=".8" stroke-width="3" fill="none" stroke-linecap="round"/><circle cx="69" cy="10" r="3.2" fill="${C.ink}"/>
  <g clip-path="url(#${c})"><rect x="0" y="0" width="100" height="100" fill="url(#${g})"/>
   <rect x="0" y="69" width="100" height="8.5" rx="4" fill="${C.ink}" opacity=".82"/><rect x="0" y="82.5" width="100" height="8.5" rx="4" fill="${C.ink}" opacity=".82"/></g>
  <ellipse cx="50" cy="56" rx="42" ry="35" fill="none" stroke="${C.ink}" stroke-opacity=".14" stroke-width="1.5"/>
  <ellipse cx="40" cy="47" rx="6" ry="8" fill="${C.ink}"/><circle cx="38.6" cy="44.4" r="2.4" fill="#fff"/>
  <ellipse cx="60" cy="47" rx="6" ry="8" fill="${C.ink}"/><circle cx="58.6" cy="44.4" r="2.4" fill="#fff"/>
  <circle cx="29" cy="57" r="6.5" fill="${C.petals[0]}" opacity=".5"/><circle cx="71" cy="57" r="6.5" fill="${C.petals[0]}" opacity=".5"/>
  <path d="M41 57 Q50 66 59 57" stroke="${C.ink}" stroke-width="3.5" fill="none" stroke-linecap="round"/></svg>`;
}

// A bloom from PR 8: eight petals, a lighter inner ring, a butter centre with seeds, a stem and two leaves.
function flower(color = C.petals[0], size = 80, stem = true) {
  const r = 14; let petals = '';
  for (let i = 0; i < 8; i++) petals += `<ellipse cx="50" cy="${36 - r*0.95}" rx="${r*0.48}" ry="${r*0.72}" fill="${color}" transform="rotate(${i*45} 50 36)"/>`;
  for (let i = 0; i < 8; i++) petals += `<ellipse cx="50" cy="${36 - r*0.62}" rx="${r*0.35}" ry="${r*0.5}" fill="#fff" opacity=".35" transform="rotate(${i*45+22} 50 36)"/>`;
  const st = stem ? `<rect x="47.5" y="40" width="5" height="52" rx="2.5" fill="${C.leafDark}"/>
   <path d="M50 74 C40 64 28 68 24 74 C34 80 44 80 50 74Z" fill="${C.leaf}"/><path d="M50 64 C60 54 72 58 76 64 C66 70 56 70 50 64Z" fill="${C.leaf}"/>` : '';
  return `<svg width="${size}" height="${size*(stem?1:0.75)}" viewBox="0 0 100 ${stem?100:75}">${st}${petals}
  <circle cx="50" cy="36" r="${r*0.56}" fill="${C.butter}"/><circle cx="46.5" cy="37.5" r="1.6" fill="${C.honeyEdge}" opacity=".7"/><circle cx="53" cy="34" r="1.6" fill="${C.honeyEdge}" opacity=".7"/></svg>`;
}
function cloud(w = 110, op = .9) {
  return `<svg width="${w}" height="${w*0.42}" viewBox="0 0 110 46"><g fill="#fff" opacity="${op}"><rect x="0" y="22" width="110" height="24" rx="12"/><circle cx="36" cy="22" r="19"/><circle cx="62" cy="18" r="23"/></g></svg>`;
}
// Three rolling hills, lit from the top, as in Art.swift.
function hills(h = 150, w = 402) {
  const hill = (hh, o, top, base) => {
    const id = uid('h'); const y0 = h - hh;
    const d = `M0 ${h} L0 ${y0 + hh} C ${w*(0.25+o*0.1)} ${y0 - hh*0.1} ${w*(0.65-o*0.1)} ${y0 + hh*0.9} ${w} ${y0 + hh*0.45} L${w} ${h}Z`;
    return `<defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${top}"/><stop offset="1" stop-color="${base}"/></linearGradient></defs><path d="${d}" fill="url(#${id})"/>`;
  };
  return `<svg class="hills" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none">${hill(h, 0, C.hillLight, C.hillFar)}${hill(h*0.73, 0.4, C.hillFar, C.hillMid)}${hill(h*0.47, 0.8, C.hillMid, C.hillNear)}</svg>`;
}
