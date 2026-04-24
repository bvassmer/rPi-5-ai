const fs = require('fs');

const file = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen edit ksampler matrix blueprint.json';
const data = JSON.parse(fs.readFileSync(file, 'utf8'));

const linkIds = new Set((data.links || []).map((l) => l[0]));

function cleanNodeLinks(node) {
  if (Array.isArray(node.inputs)) {
    for (const input of node.inputs) {
      if (input && typeof input.link === 'number' && !linkIds.has(input.link)) {
        input.link = null;
      }
    }
  }

  if (Array.isArray(node.outputs)) {
    for (const output of node.outputs) {
      if (output && Array.isArray(output.links)) {
        output.links = output.links.filter((id) => linkIds.has(id));
      }
    }
  }
}

for (const node of data.nodes || []) {
  cleanNodeLinks(node);
}

for (const sg of data.definitions?.subgraphs || []) {
  const sgLinkIds = new Set((sg.links || []).map((l) => (Array.isArray(l) ? l[0] : l.id)));

  for (const node of sg.nodes || []) {
    if (Array.isArray(node.inputs)) {
      for (const input of node.inputs) {
        if (input && typeof input.link === 'number' && !sgLinkIds.has(input.link)) {
          input.link = null;
        }
      }
    }

    if (Array.isArray(node.outputs)) {
      for (const output of node.outputs) {
        if (output && Array.isArray(output.links)) {
          output.links = output.links.filter((id) => sgLinkIds.has(id));
        }
      }
    }
  }
}

fs.writeFileSync(file, JSON.stringify(data));

const node433 = (data.nodes || []).find((n) => n.id === 433);
const node434 = (data.nodes || []).find((n) => n.id === 434);
const node435 = (data.nodes || []).find((n) => n.id === 435);

console.log('Sanitized dangling links');
console.log('Node433 prompt link:', node433?.inputs?.[3]?.link ?? 'n/a');
console.log('Node434 prompt link:', node434?.inputs?.[1]?.link ?? 'n/a');
console.log('Node435 output links:', JSON.stringify(node435?.outputs?.[0]?.links ?? []));
