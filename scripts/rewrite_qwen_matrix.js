const fs = require('fs');

const file = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen edit ksampler matrix blueprint.json';
const data = JSON.parse(fs.readFileSync(file, 'utf8'));

const nodes = data.nodes;
const byId = new Map(nodes.map((n) => [n.id, n]));

const xyTop = byId.get(442);
const xyBottom = byId.get(441);
if (!xyTop || !xyBottom) {
  throw new Error('Could not find XY nodes 442/441');
}

const topCount = Number(xyTop.widgets_values?.[2] || 0);
const bottomCount = Number(xyBottom.widgets_values?.[2] || 0);
const tops = (xyTop.widgets_values || []).slice(3, 3 + topCount).filter(Boolean);
const bottoms = (xyBottom.widgets_values || []).slice(3, 3 + bottomCount).filter(Boolean);

if (tops.length < 1 || bottoms.length < 1) {
  throw new Error('XY value lists are empty');
}

const top3 = tops.slice(0, 3);
const bottom3 = bottoms.slice(0, 3);
const combos = [];
for (const t of top3) {
  for (const b of bottom3) {
    combos.push({ top: t, bottom: b, prompt: `${t}, ${b}` });
  }
}

const promptNode = byId.get(435);
const subgraphNode = byId.get(434);
const saveNode = byId.get(342);
if (!promptNode || !subgraphNode || !saveNode) {
  throw new Error('Could not find baseline nodes 435/434/342');
}

// Remove broken XY script link and clear references.
data.links = (data.links || []).filter((l) => l[0] !== 708);
const ksEff = byId.get(440);
if (ksEff && Array.isArray(ksEff.inputs) && ksEff.inputs[5]) {
  ksEff.inputs[5].link = null;
}
const xyPlot = byId.get(439);
if (xyPlot && Array.isArray(xyPlot.outputs) && xyPlot.outputs[0]) {
  xyPlot.outputs[0].links = [];
}

// Keep only stable base links that are required by the visible Qwen path.
const keepLinkIds = new Set([695, 696]);
const rebuiltLinks = data.links.filter((l) => keepLinkIds.has(l[0]));

// Branch 01 uses existing baseline nodes.
promptNode.title = 'Prompt 01';
promptNode.widgets_values = [combos[0].prompt];
subgraphNode.title = 'Qwen Edit 01';
subgraphNode.mode = 0;
subgraphNode.pos = [80, 500];
saveNode.title = 'Save 01';
saveNode.mode = 0;
saveNode.pos = [520, 500];
saveNode.widgets_values = ['qwen_edit_matrix_01'];

let lastNodeId = Number(data.last_node_id || 442);
let lastLinkId = Number(data.last_link_id || 708);

function nextNodeId() {
  lastNodeId += 1;
  return lastNodeId;
}

function nextLinkId() {
  lastLinkId += 1;
  return lastLinkId;
}

// First branch links
rebuiltLinks.push([701, 78, 0, 434, 0, 'IMAGE']);
rebuiltLinks.push([704, 435, 0, 434, 1, 'STRING']);
rebuiltLinks.push([700, 434, 0, 342, 0, 'IMAGE']);

const templatePrompt = JSON.parse(JSON.stringify(promptNode));
const templateSubgraph = JSON.parse(JSON.stringify(subgraphNode));
const templateSave = JSON.parse(JSON.stringify(saveNode));

const xBase = 80;
const yBase = 860;
const colW = 720;
const rowH = 430;

for (let i = 1; i < combos.length; i++) {
  const idx = i + 1;
  const row = Math.floor(i / 3);
  const col = i % 3;
  const px = xBase + col * colW;
  const py = yBase + row * rowH;

  const pId = nextNodeId();
  const sId = nextNodeId();
  const vId = nextNodeId();

  const p = JSON.parse(JSON.stringify(templatePrompt));
  p.id = pId;
  p.title = `Prompt ${String(idx).padStart(2, '0')}`;
  p.pos = [px - 480, py];
  p.mode = 0;
  p.outputs[0].links = [];
  p.widgets_values = [combos[i].prompt];

  const s = JSON.parse(JSON.stringify(templateSubgraph));
  s.id = sId;
  s.title = `Qwen Edit ${String(idx).padStart(2, '0')}`;
  s.pos = [px, py];
  s.mode = 0;
  s.inputs[0].link = null;
  s.inputs[1].link = null;
  s.outputs[0].links = [];

  const v = JSON.parse(JSON.stringify(templateSave));
  v.id = vId;
  v.title = `Save ${String(idx).padStart(2, '0')}`;
  v.pos = [px + 440, py];
  v.mode = 0;
  v.inputs[0].link = null;
  v.widgets_values = [`qwen_edit_matrix_${String(idx).padStart(2, '0')}`];

  const lImg = nextLinkId();
  const lTxt = nextLinkId();
  const lOut = nextLinkId();

  p.outputs[0].links = [lTxt];
  s.inputs[0].link = lImg;
  s.inputs[1].link = lTxt;
  s.outputs[0].links = [lOut];
  v.inputs[0].link = lOut;

  rebuiltLinks.push([lImg, 78, 0, sId, 0, 'IMAGE']);
  rebuiltLinks.push([lTxt, pId, 0, sId, 1, 'STRING']);
  rebuiltLinks.push([lOut, sId, 0, vId, 0, 'IMAGE']);

  nodes.push(p, s, v);
}

data.links = rebuiltLinks.sort((a, b) => a[0] - b[0]);
data.last_node_id = lastNodeId;
data.last_link_id = lastLinkId;

fs.writeFileSync(file, JSON.stringify(data));

console.log(`Wrote ${file}`);
console.log(`Combos used: ${combos.length}`);
for (let i = 0; i < combos.length; i++) {
  const c = combos[i];
  console.log(`${String(i + 1).padStart(2, '0')}: ${c.top} | ${c.bottom}`);
}
