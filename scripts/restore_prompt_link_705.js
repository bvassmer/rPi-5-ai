const fs = require('fs');

const p = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen edit ksampler matrix blueprint.json';
const d = JSON.parse(fs.readFileSync(p, 'utf8'));
const n = (id) => d.nodes.find((x) => x.id === id);

const n433 = n(433);
const n435 = n(435);
if (!n433 || !n435) {
  throw new Error('missing node 433 or 435');
}

if (!Array.isArray(d.links)) {
  d.links = [];
}

if (!d.links.some((l) => l[0] === 705)) {
  d.links.push([705, 435, 0, 433, 3, 'STRING']);
}

if (Array.isArray(n433.inputs) && n433.inputs[3]) {
  n433.inputs[3].link = 705;
}

if (Array.isArray(n435.outputs) && n435.outputs[0]) {
  const outs = Array.isArray(n435.outputs[0].links) ? n435.outputs[0].links : [];
  if (!outs.includes(705)) outs.push(705);
  n435.outputs[0].links = outs.sort((a, b) => a - b);
}

if ((d.last_link_id || 0) < 705) {
  d.last_link_id = 705;
}

d.links.sort((a, b) => a[0] - b[0]);

fs.writeFileSync(p, JSON.stringify(d));

console.log('restored link 705');
