const fs = require('fs');

const p = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen xy dynamic matrix.json';
const d = JSON.parse(fs.readFileSync(p, 'utf8'));
const ids = new Set((d.links || []).map((l) => l[0]));

let badIn = 0;
let badOut = 0;

for (const n of d.nodes || []) {
  for (const i of n.inputs || []) {
    if (typeof i.link === 'number' && !ids.has(i.link)) badIn += 1;
  }
  for (const o of n.outputs || []) {
    for (const lid of o.links || []) {
      if (!ids.has(lid)) badOut += 1;
    }
  }
}

console.log({ nodes: (d.nodes || []).length, links: (d.links || []).length, badIn, badOut });
