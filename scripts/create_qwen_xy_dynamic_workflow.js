const fs = require('fs');

const sourceXY = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/image changer.json';
const sourceRaw = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen edit ksampler matrix blueprint.json';
const target = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen xy dynamic matrix.json';

const xy = JSON.parse(fs.readFileSync(sourceXY, 'utf8'));
const raw = JSON.parse(fs.readFileSync(sourceRaw, 'utf8'));

const xyNodes = xy.nodes || [];

function pickFirst(nodes, type) {
  const n = nodes.find((x) => x.type === type);
  if (!n) throw new Error(`Missing node type ${type}`);
  return n;
}

const note = pickFirst(xyNodes, 'MarkdownNote');
const load = pickFirst(xyNodes, 'LoadImage');
const prompt = pickFirst(xyNodes, 'PrimitiveStringMultiline');
const save = pickFirst(xyNodes, 'SaveImage');
const xyInputs = xyNodes.filter((n) => n.type === 'XY Input: Prompt S/R');
if (xyInputs.length < 2) throw new Error('Need two XY input nodes');
const xyX = xyInputs[0];
const xyY = xyInputs[1];
const xyPlot = pickFirst(xyNodes, 'XY Plot');
const kEff = pickFirst(xyNodes, 'KSampler (Efficient)');

const rawSubgraphs = raw.definitions?.subgraphs || [];
const rawLatent = rawSubgraphs.find((s) => (s.name || '').includes('Raw Latent'));
if (!rawLatent) throw new Error('Missing Raw Latent subgraph in sourceRaw');

const rawNodes = rawLatent.nodes || [];
const rawByType = {};
for (const n of rawNodes) {
  rawByType[n.type] = rawByType[n.type] || [];
  rawByType[n.type].push(n);
}

function rawOne(type, index = 0) {
  const arr = rawByType[type] || [];
  if (!arr[index]) throw new Error(`Missing raw node ${type}[${index}]`);
  return JSON.parse(JSON.stringify(arr[index]));
}

const unet = rawOne('UNETLoader');
const lora = rawOne('LoraLoaderModelOnly');
const sampleAura = rawOne('ModelSamplingAuraFlow');
const cfgNorm = rawOne('CFGNorm');
const clip = rawOne('CLIPLoader');
const vae = rawOne('VAELoader');
const scale = rawOne('FluxKontextImageScale');
const vaeEncode = rawOne('VAEEncode');
const txtPos = rawOne('TextEncodeQwenImageEditPlus', 0);
const txtNeg = rawOne('TextEncodeQwenImageEditPlus', 1);
const refLatent = rawOne('ReferenceLatent');

const nodes = [
  JSON.parse(JSON.stringify(note)),
  JSON.parse(JSON.stringify(load)),
  JSON.parse(JSON.stringify(prompt)),
  JSON.parse(JSON.stringify(save)),
  JSON.parse(JSON.stringify(xyX)),
  JSON.parse(JSON.stringify(xyY)),
  JSON.parse(JSON.stringify(xyPlot)),
  JSON.parse(JSON.stringify(kEff)),
  unet,
  lora,
  sampleAura,
  cfgNorm,
  clip,
  vae,
  scale,
  vaeEncode,
  txtPos,
  txtNeg,
  refLatent,
];

const n = new Map(nodes.map((x) => [x.id, x]));

const promptNode = n.get(prompt.id);
const saveNode = n.get(save.id);
const kEffNode = n.get(kEff.id);
const xyXNode = n.get(xyX.id);
const xyYNode = n.get(xyY.id);
const xyPlotNode = n.get(xyPlot.id);

promptNode.title = 'Prompt Template';
if (!Array.isArray(promptNode.widgets_values) || !promptNode.widgets_values[0]) {
  promptNode.widgets_values = ['TOPS, BOTTOMS'];
}
saveNode.title = 'Save Matrix Images';
saveNode.widgets_values = ['qwen_xy_dynamic'];
saveNode.mode = 0;
kEffNode.title = 'KSampler (Efficient) - XY Driven';
kEffNode.mode = 0;

// Clean prompts for raw text encoders.
txtPos.widgets_values = [''];
txtNeg.widgets_values = [''];

// Layout
n.get(load.id).pos = [-1200, 240];
n.get(scale.id).pos = [-900, 240];
n.get(vaeEncode.id).pos = [-650, 240];
n.get(clip.id).pos = [-1200, 560];
n.get(vae.id).pos = [-1200, 710];
n.get(unet.id).pos = [-1200, 20];
n.get(lora.id).pos = [-820, 20];
n.get(sampleAura.id).pos = [-440, 20];
n.get(cfgNorm.id).pos = [-80, 20];
n.get(prompt.id).pos = [-830, 560];
n.get(txtPos.id).pos = [-420, 520];
n.get(txtNeg.id).pos = [-420, 760];
n.get(refLatent.id).pos = [-80, 520];
n.get(kEff.id).pos = [320, 180];
n.get(save.id).pos = [740, 180];
n.get(xyX.id).pos = [320, -520];
n.get(xyY.id).pos = [650, -520];
n.get(xyPlot.id).pos = [980, -520];

xyXNode.mode = 0;
xyYNode.mode = 0;
xyPlotNode.mode = 0;

const links = [];
function add(id, fromNode, fromSlot, toNode, toSlot, type) {
  links.push([id, fromNode, fromSlot, toNode, toSlot, type]);
}

add(900, load.id, 0, scale.id, 0, 'IMAGE');
add(901, scale.id, 0, vaeEncode.id, 0, 'IMAGE');
add(902, vae.id, 0, vaeEncode.id, 1, 'VAE');
add(903, vaeEncode.id, 0, refLatent.id, 1, 'LATENT');

add(904, unet.id, 0, lora.id, 0, 'MODEL');
add(905, lora.id, 0, sampleAura.id, 0, 'MODEL');
add(906, sampleAura.id, 0, cfgNorm.id, 0, 'MODEL');
add(907, cfgNorm.id, 0, kEff.id, 0, 'MODEL');

add(908, clip.id, 0, txtPos.id, 0, 'CLIP');
add(909, clip.id, 0, txtNeg.id, 0, 'CLIP');
add(910, prompt.id, 0, txtPos.id, 5, 'STRING');
add(911, txtPos.id, 0, refLatent.id, 0, 'CONDITIONING');
add(912, refLatent.id, 0, kEff.id, 1, 'CONDITIONING');
add(913, txtNeg.id, 0, kEff.id, 2, 'CONDITIONING');
add(914, vaeEncode.id, 0, kEff.id, 3, 'LATENT');
add(915, vae.id, 0, kEff.id, 4, 'VAE');

add(916, xyX.id, 0, xyPlot.id, 1, 'XY');
add(917, xyY.id, 0, xyPlot.id, 2, 'XY');
add(918, xyPlot.id, 0, kEff.id, 5, 'SCRIPT');

add(919, kEff.id, 5, save.id, 0, 'IMAGE');

for (const node of nodes) {
  if (Array.isArray(node.inputs)) {
    for (const i of node.inputs) i.link = null;
  }
  if (Array.isArray(node.outputs)) {
    for (const o of node.outputs) o.links = [];
  }
}

for (const l of links) {
  const [id, fromNode, fromSlot, toNode, toSlot] = l;
  const from = n.get(fromNode);
  const to = n.get(toNode);
  if (from && from.outputs && from.outputs[fromSlot]) {
    from.outputs[fromSlot].links = from.outputs[fromSlot].links || [];
    from.outputs[fromSlot].links.push(id);
  }
  if (to && to.inputs && to.inputs[toSlot]) {
    to.inputs[toSlot].link = id;
  }
}

const out = {
  ...xy,
  nodes,
  links,
  groups: [],
  last_node_id: Math.max(...nodes.map((x) => x.id)),
  last_link_id: 919,
  definitions: raw.definitions || xy.definitions || { subgraphs: [] },
};

fs.writeFileSync(target, JSON.stringify(out));

console.log('Created', target);
console.log('Nodes:', nodes.length, 'Links:', links.length);
console.log('Prompt template:', promptNode.widgets_values[0]);
console.log('Matrix size control X/Y:', xyXNode.widgets_values?.[2], xyYNode.widgets_values?.[2]);
