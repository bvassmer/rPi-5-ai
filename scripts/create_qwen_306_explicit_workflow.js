const fs = require('fs');

const source = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen edit ksampler matrix blueprint.json';
const target = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen explicit 306 batch.json';

const src = JSON.parse(fs.readFileSync(source, 'utf8'));
const srcNodes = src.nodes || [];
const byId = new Map(srcNodes.map((n) => [n.id, n]));

const loadImage = byId.get(78);
const xyTop = byId.get(442) || byId.get(441);
const xyBottom = byId.get(441) || byId.get(442);

if (!loadImage || !xyTop || !xyBottom) {
  throw new Error('Required source nodes not found (78/441/442)');
}

function getValues(xyNode) {
  const count = Number(xyNode.widgets_values?.[2] || 0);
  return (xyNode.widgets_values || []).slice(3, 3 + count).filter(Boolean);
}

// Use replacement entries only to get exactly 18 x 17 = 306, no base placeholder row/col.
const tops = getValues(byId.get(442)).slice(0, 18);
const bottoms = getValues(byId.get(441)).slice(0, 17);

if (tops.length !== 18 || bottoms.length !== 17) {
  throw new Error(`Unexpected list lengths: tops=${tops.length}, bottoms=${bottoms.length}`);
}

const combos = [];
for (const t of tops) {
  for (const b of bottoms) {
    combos.push(`${t}, ${b}`);
  }
}

const rawType = '090e935a-ca0d-4191-8f17-eba77774e4c2';

const note = {
  id: 1,
  type: 'MarkdownNote',
  pos: [-1550, -380],
  size: [700, 220],
  flags: {},
  order: 0,
  mode: 0,
  inputs: [],
  outputs: [],
  title: 'Qwen Explicit 306 Batch',
  properties: {},
  widgets_values: [
    'Deterministic 306-output Qwen image-edit workflow (18 tops x 17 bottoms).\n\nThis avoids XY Prompt S/R blending issues by creating one explicit prompt per branch.\n\nPrompt format: "<TOP>, <BOTTOM>"\nAll branches share the same source image.'
  ],
  color: '#432',
  bgcolor: '#000'
};

const load = JSON.parse(JSON.stringify(loadImage));
load.id = 78;
load.pos = [-1490, 80];
load.outputs[0].links = [];
load.outputs[1].links = [];

const nodes = [note, load];
const links = [];

let nextNodeId = 1000;
let nextLinkId = 2000;

function mkPromptNode(promptText, idx, x, y) {
  return {
    id: nextNodeId++,
    type: 'PrimitiveStringMultiline',
    pos: [x, y],
    size: [430, 200],
    flags: {},
    order: 1,
    mode: 0,
    inputs: [
      { localized_name: 'value', name: 'value', type: 'STRING', widget: { name: 'value' }, link: null }
    ],
    outputs: [
      { localized_name: 'STRING', name: 'STRING', type: 'STRING', links: [] }
    ],
    title: `Prompt ${String(idx).padStart(3, '0')}`,
    properties: { 'Node name for S&R': 'PrimitiveStringMultiline' },
    widgets_values: [promptText]
  };
}

function mkSubgraphNode(idx, x, y) {
  return {
    id: nextNodeId++,
    type: rawType,
    pos: [x, y],
    size: [400, 470],
    flags: {},
    order: 2,
    mode: 0,
    inputs: [
      { localized_name: 'image', name: 'image', type: 'IMAGE', link: null },
      { name: 'prompt', type: 'STRING', widget: { name: 'prompt' }, link: null }
    ],
    outputs: [
      { localized_name: 'IMAGE', name: 'IMAGE', type: 'IMAGE', links: [] }
    ],
    properties: {
      proxyWidgets: [['348', 'prompt'], ['340', 'seed'], ['340', 'control_after_generate']]
    },
    widgets_values: [],
    title: `Qwen Edit ${String(idx).padStart(3, '0')}`
  };
}

function mkSaveNode(idx, x, y) {
  return {
    id: nextNodeId++,
    type: 'SaveImage',
    pos: [x, y],
    size: [770, 520],
    flags: {},
    order: 3,
    mode: 0,
    inputs: [
      { localized_name: 'images', name: 'images', type: 'IMAGE', link: null },
      { localized_name: 'filename_prefix', name: 'filename_prefix', type: 'STRING', widget: { name: 'filename_prefix' }, link: null }
    ],
    outputs: [],
    properties: {
      'Node name for S&R': 'SaveImage',
      cnr_id: 'comfy-core',
      ver: '0.3.48'
    },
    widgets_values: [`qwen_explicit_306_${String(idx).padStart(3, '0')}`]
  };
}

const cols = 6;
const startX = -900;
const startY = 80;
const colGap = 1180;
const rowGap = 430;

for (let i = 0; i < combos.length; i++) {
  const idx = i + 1;
  const row = Math.floor(i / cols);
  const col = i % cols;
  const baseX = startX + col * colGap;
  const baseY = startY + row * rowGap;

  const p = mkPromptNode(combos[i], idx, baseX - 500, baseY);
  const q = mkSubgraphNode(idx, baseX, baseY);
  const s = mkSaveNode(idx, baseX + 450, baseY);

  const linkImage = nextLinkId++;
  const linkPrompt = nextLinkId++;
  const linkOutput = nextLinkId++;

  p.outputs[0].links = [linkPrompt];
  q.inputs[0].link = linkImage;
  q.inputs[1].link = linkPrompt;
  q.outputs[0].links = [linkOutput];
  s.inputs[0].link = linkOutput;

  links.push([linkImage, 78, 0, q.id, 0, 'IMAGE']);
  links.push([linkPrompt, p.id, 0, q.id, 1, 'STRING']);
  links.push([linkOutput, q.id, 0, s.id, 0, 'IMAGE']);

  load.outputs[0].links.push(linkImage);

  nodes.push(p, q, s);
}

const out = {
  ...src,
  id: 'qwen-explicit-306-batch',
  revision: 1,
  nodes,
  links,
  groups: [],
  last_node_id: nextNodeId - 1,
  last_link_id: nextLinkId - 1,
  extra: {
    ...(src.extra || {}),
    ds: { scale: 0.28, offset: [1200, 380] }
  }
};

// Optional quality bump inside raw-latent subgraph definition:
// set KSampler steps/cfg to 20/2.5 and disable lightning LoRA strength.
for (const sg of out.definitions?.subgraphs || []) {
  if (sg.id === rawType) {
    for (const n of sg.nodes || []) {
      if (n.type === 'KSampler' && Array.isArray(n.widgets_values) && n.widgets_values.length >= 4) {
        n.widgets_values[2] = 20;
        n.widgets_values[3] = 2.5;
      }
      if (n.type === 'LoraLoaderModelOnly' && Array.isArray(n.widgets_values) && n.widgets_values.length >= 2) {
        n.widgets_values[1] = 0;
      }
    }
  }
}

fs.writeFileSync(target, JSON.stringify(out));
console.log(`Created ${target}`);
console.log(`Combos: ${combos.length}`);
console.log(`Nodes: ${nodes.length}, Links: ${links.length}`);
