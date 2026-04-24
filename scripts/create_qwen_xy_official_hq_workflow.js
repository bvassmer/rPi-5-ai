const fs = require('fs');

const target = '/Users/benjaminvassmer/ai/ComfyUI/user/default/workflows/qwen xy official hq matrix.json';

const workflow = {
  id: 'qwen-xy-official-hq-matrix',
  revision: 1,
  last_node_id: 17,
  last_link_id: 121,
  nodes: [
    {
      id: 1,
      type: 'MarkdownNote',
      pos: [-1520, -420],
      size: [620, 320],
      flags: {},
      order: 0,
      mode: 0,
      inputs: [],
      outputs: [],
      title: 'Qwen XY HQ Notes',
      properties: {},
      widgets_values: [
        'High-quality Qwen Image Edit XY workflow.\n\nModels:\n- diffusion: qwen_image_edit_2509_fp8_e4m3fn.safetensors\n- text encoder: qwen_2.5_vl_7b_fp8_scaled.safetensors\n- vae: qwen_image_vae.safetensors\n\nQuality defaults:\n- no lightning LoRA\n- steps: 20\n- cfg: 2.5\n- input image scaled to 1.5 megapixels\n\nPrompt template uses TOP and BOTTOM placeholders.\nXY Plot should be set to Images for separate outputs.'
      ],
      color: '#432',
      bgcolor: '#000'
    },
    {
      id: 2,
      type: 'LoadImage',
      pos: [-1490, 40],
      size: [300, 340],
      flags: {},
      order: 1,
      mode: 0,
      inputs: [
        { localized_name: 'image', name: 'image', type: 'COMBO', widget: { name: 'image' }, link: null },
        { localized_name: 'choose file to upload', name: 'upload', type: 'IMAGEUPLOAD', widget: { name: 'upload' }, link: null }
      ],
      outputs: [
        { localized_name: 'IMAGE', name: 'IMAGE', type: 'IMAGE', links: [101] },
        { localized_name: 'MASK', name: 'MASK', type: 'MASK', links: [] }
      ],
      properties: { 'Node name for S&R': 'LoadImage', cnr_id: 'comfy-core', ver: '0.3.50' },
      widgets_values: ['blonde-sm-5-aaa.png', 'image']
    },
    {
      id: 3,
      type: 'ImageScaleToTotalPixels',
      pos: [-1110, 40],
      size: [280, 106],
      flags: {},
      order: 2,
      mode: 0,
      inputs: [
        { localized_name: 'image', name: 'image', type: 'IMAGE', link: 101 }
      ],
      outputs: [
        { localized_name: 'IMAGE', name: 'IMAGE', type: 'IMAGE', links: [102, 103, 104] }
      ],
      properties: { 'Node name for S&R': 'ImageScaleToTotalPixels', cnr_id: 'comfy-core', ver: '0.3.50' },
      widgets_values: ['lanczos', 1.5, 1]
    },
    {
      id: 4,
      type: 'UNETLoader',
      pos: [-1490, 470],
      size: [330, 90],
      flags: {},
      order: 3,
      mode: 0,
      inputs: [
        { localized_name: 'unet_name', name: 'unet_name', type: 'COMBO', widget: { name: 'unet_name' }, link: null },
        { localized_name: 'weight_dtype', name: 'weight_dtype', type: 'COMBO', widget: { name: 'weight_dtype' }, link: null }
      ],
      outputs: [
        { localized_name: 'MODEL', name: 'MODEL', type: 'MODEL', slot_index: 0, links: [105] }
      ],
      properties: { 'Node name for S&R': 'UNETLoader', cnr_id: 'comfy-core', ver: '0.3.48' },
      widgets_values: ['qwen_image_edit_2509_fp8_e4m3fn.safetensors', 'default']
    },
    {
      id: 5,
      type: 'ModelSamplingAuraFlow',
      pos: [-1080, 470],
      size: [290, 60],
      flags: {},
      order: 4,
      mode: 0,
      inputs: [
        { localized_name: 'model', name: 'model', type: 'MODEL', link: 105 },
        { localized_name: 'shift', name: 'shift', type: 'FLOAT', widget: { name: 'shift' }, link: null }
      ],
      outputs: [
        { localized_name: 'MODEL', name: 'MODEL', type: 'MODEL', links: [106] }
      ],
      properties: { 'Node name for S&R': 'ModelSamplingAuraFlow', cnr_id: 'comfy-core', ver: '0.3.48' },
      widgets_values: [3]
    },
    {
      id: 6,
      type: 'CFGNorm',
      pos: [-720, 470],
      size: [290, 60],
      flags: {},
      order: 5,
      mode: 0,
      inputs: [
        { localized_name: 'model', name: 'model', type: 'MODEL', link: 106 },
        { localized_name: 'strength', name: 'strength', type: 'FLOAT', widget: { name: 'strength' }, link: null }
      ],
      outputs: [
        { localized_name: 'patched_model', name: 'patched_model', type: 'MODEL', links: [107] }
      ],
      properties: { 'Node name for S&R': 'CFGNorm', cnr_id: 'comfy-core', ver: '0.3.50' },
      widgets_values: [1]
    },
    {
      id: 7,
      type: 'CLIPLoader',
      pos: [-1490, 650],
      size: [330, 110],
      flags: {},
      order: 6,
      mode: 0,
      inputs: [
        { localized_name: 'clip_name', name: 'clip_name', type: 'COMBO', widget: { name: 'clip_name' }, link: null },
        { localized_name: 'type', name: 'type', type: 'COMBO', widget: { name: 'type' }, link: null },
        { localized_name: 'device', name: 'device', shape: 7, type: 'COMBO', widget: { name: 'device' }, link: null }
      ],
      outputs: [
        { localized_name: 'CLIP', name: 'CLIP', type: 'CLIP', slot_index: 0, links: [108, 109] }
      ],
      properties: { 'Node name for S&R': 'CLIPLoader', cnr_id: 'comfy-core', ver: '0.3.48' },
      widgets_values: ['qwen_2.5_vl_7b_fp8_scaled.safetensors', 'qwen_image', 'default']
    },
    {
      id: 8,
      type: 'VAELoader',
      pos: [-1490, 830],
      size: [330, 60],
      flags: {},
      order: 7,
      mode: 0,
      inputs: [
        { localized_name: 'vae_name', name: 'vae_name', type: 'COMBO', widget: { name: 'vae_name' }, link: null }
      ],
      outputs: [
        { localized_name: 'VAE', name: 'VAE', type: 'VAE', slot_index: 0, links: [110, 111, 112, 113] }
      ],
      properties: { 'Node name for S&R': 'VAELoader', cnr_id: 'comfy-core', ver: '0.3.48' },
      widgets_values: ['qwen_image_vae.safetensors']
    },
    {
      id: 9,
      type: 'PrimitiveStringMultiline',
      pos: [-1120, 660],
      size: [420, 180],
      flags: {},
      order: 8,
      mode: 0,
      inputs: [
        { localized_name: 'value', name: 'value', type: 'STRING', widget: { name: 'value' }, link: null }
      ],
      outputs: [
        { localized_name: 'STRING', name: 'STRING', type: 'STRING', links: [114] }
      ],
      title: 'Prompt Template',
      properties: { 'Node name for S&R': 'PrimitiveStringMultiline' },
      widgets_values: ['this person wearing TOP and BOTTOM, do not change background, do not change pose, consistent lighting, preserve face and body proportions']
    },
    {
      id: 10,
      type: 'TextEncodeQwenImageEdit',
      pos: [-680, 640],
      size: [360, 150],
      flags: {},
      order: 9,
      mode: 0,
      inputs: [
        { localized_name: 'clip', name: 'clip', type: 'CLIP', link: 108 },
        { localized_name: 'vae', name: 'vae', shape: 7, type: 'VAE', link: 110 },
        { localized_name: 'image', name: 'image', shape: 7, type: 'IMAGE', link: 102 },
        { localized_name: 'prompt', name: 'prompt', type: 'STRING', widget: { name: 'prompt' }, link: 114 }
      ],
      outputs: [
        { localized_name: 'CONDITIONING', name: 'CONDITIONING', type: 'CONDITIONING', links: [115] }
      ],
      properties: { 'Node name for S&R': 'TextEncodeQwenImageEdit', cnr_id: 'comfy-core', ver: '0.3.50' },
      widgets_values: [''],
      color: '#232',
      bgcolor: '#353'
    },
    {
      id: 11,
      type: 'TextEncodeQwenImageEdit',
      pos: [-680, 850],
      size: [360, 150],
      flags: {},
      order: 10,
      mode: 0,
      inputs: [
        { localized_name: 'clip', name: 'clip', type: 'CLIP', link: 109 },
        { localized_name: 'vae', name: 'vae', shape: 7, type: 'VAE', link: 111 },
        { localized_name: 'image', name: 'image', shape: 7, type: 'IMAGE', link: 103 },
        { localized_name: 'prompt', name: 'prompt', type: 'STRING', widget: { name: 'prompt' }, link: null }
      ],
      outputs: [
        { localized_name: 'CONDITIONING', name: 'CONDITIONING', type: 'CONDITIONING', links: [116] }
      ],
      properties: { 'Node name for S&R': 'TextEncodeQwenImageEdit', cnr_id: 'comfy-core', ver: '0.3.50' },
      widgets_values: [''],
      color: '#223',
      bgcolor: '#335'
    },
    {
      id: 12,
      type: 'VAEEncode',
      pos: [-690, 120],
      size: [170, 46],
      flags: {},
      order: 11,
      mode: 0,
      inputs: [
        { localized_name: 'pixels', name: 'pixels', type: 'IMAGE', link: 104 },
        { localized_name: 'vae', name: 'vae', type: 'VAE', link: 112 }
      ],
      outputs: [
        { localized_name: 'LATENT', name: 'LATENT', type: 'LATENT', links: [117] }
      ],
      properties: { 'Node name for S&R': 'VAEEncode', cnr_id: 'comfy-core', ver: '0.3.50' },
      widgets_values: []
    },
    {
      id: 13,
      type: 'KSampler (Efficient)',
      pos: [-250, 220],
      size: [325, 350],
      flags: {},
      order: 15,
      mode: 0,
      inputs: [
        { localized_name: 'model', name: 'model', type: 'MODEL', link: 107 },
        { localized_name: 'positive', name: 'positive', type: 'CONDITIONING', link: 115 },
        { localized_name: 'negative', name: 'negative', type: 'CONDITIONING', link: 116 },
        { localized_name: 'latent_image', name: 'latent_image', type: 'LATENT', link: 117 },
        { localized_name: 'optional_vae', name: 'optional_vae', shape: 7, type: 'VAE', link: 113 },
        { localized_name: 'script', name: 'script', shape: 7, type: 'SCRIPT', link: 120 },
        { localized_name: 'seed', name: 'seed', type: 'INT', widget: { name: 'seed' }, link: null },
        { localized_name: 'steps', name: 'steps', type: 'INT', widget: { name: 'steps' }, link: null },
        { localized_name: 'cfg', name: 'cfg', type: 'FLOAT', widget: { name: 'cfg' }, link: null },
        { localized_name: 'sampler_name', name: 'sampler_name', type: 'COMBO', widget: { name: 'sampler_name' }, link: null },
        { localized_name: 'scheduler', name: 'scheduler', type: 'COMBO', widget: { name: 'scheduler' }, link: null },
        { localized_name: 'denoise', name: 'denoise', type: 'FLOAT', widget: { name: 'denoise' }, link: null },
        { localized_name: 'preview_method', name: 'preview_method', type: 'COMBO', widget: { name: 'preview_method' }, link: null },
        { localized_name: 'vae_decode', name: 'vae_decode', type: 'COMBO', widget: { name: 'vae_decode' }, link: null }
      ],
      outputs: [
        { localized_name: 'MODEL', name: 'MODEL', type: 'MODEL', links: [] },
        { localized_name: 'CONDITIONING+', name: 'CONDITIONING+', type: 'CONDITIONING', links: [] },
        { localized_name: 'CONDITIONING-', name: 'CONDITIONING-', type: 'CONDITIONING', links: [] },
        { localized_name: 'LATENT', name: 'LATENT', type: 'LATENT', links: [] },
        { localized_name: 'VAE', name: 'VAE', type: 'VAE', links: [] },
        { localized_name: 'IMAGE', name: 'IMAGE', type: 'IMAGE', links: [121] }
      ],
      title: 'KSampler (Efficient) - Official Qwen Path',
      properties: { 'Node name for S&R': 'KSampler (Efficient)' },
      widgets_values: [-1, null, 20, 2.5, 'euler', 'simple', 1, 'auto', 'true'],
      color: '#443322',
      bgcolor: '#665533',
      shape: 'box'
    },
    {
      id: 14,
      type: 'XY Input: Prompt S/R',
      pos: [180, -120],
      size: [270, 562],
      flags: {},
      order: 12,
      mode: 0,
      inputs: [],
      outputs: [
        { localized_name: 'X or Y', name: 'X or Y', type: 'XY', links: [118] }
      ],
      properties: { 'Node name for S&R': 'XY Input: Prompt S/R' },
      widgets_values: ['positive', 'TOP', 18, 'red tight tshirt', 'blue tight tshirt', 'green tight tshirt', 'yellow tight tshirt', 'purple tight tshirt', 'black tight tshirt', 'white tight tshirt', 'grey heather tight tshirt', 'camo tight tshirt', 'red crop top', 'blue crop top', 'green crop top', 'yellow crop top', 'purple crop top', 'black crop top', 'white crop top', 'grey heather crop top', 'camo crop top', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''],
      color: '#223333',
      bgcolor: '#335555',
      shape: 'box'
    },
    {
      id: 15,
      type: 'XY Input: Prompt S/R',
      pos: [500, -120],
      size: [270, 538],
      flags: {},
      order: 13,
      mode: 0,
      inputs: [],
      outputs: [
        { localized_name: 'X or Y', name: 'X or Y', type: 'XY', links: [119] }
      ],
      properties: { 'Node name for S&R': 'XY Input: Prompt S/R' },
      widgets_values: ['positive', 'BOTTOM', 17, 'short jean shorts', 'tight jeans with no rips', 'tight jeans with rips', 'tight jeans with a lot of rips', 'white miniskirt', 'black miniskirt', 'white pleated skirt', 'black pleated skirt', 'white short skirt', 'black short skirt', 'white yoga pants', 'black yoga pants', 'blue yoga pants', 'white short leggings', 'black short leggings', 'baggy jeans', 'baggy jeans with rips', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''],
      color: '#223333',
      bgcolor: '#335555',
      shape: 'box'
    },
    {
      id: 16,
      type: 'XY Plot',
      pos: [840, -80],
      size: [298, 194],
      flags: {},
      order: 14,
      mode: 0,
      inputs: [
        { localized_name: 'dependencies', name: 'dependencies', shape: 7, type: 'DEPENDENCIES', link: null },
        { localized_name: 'X', name: 'X', shape: 7, type: 'XY', link: 118 },
        { localized_name: 'Y', name: 'Y', shape: 7, type: 'XY', link: 119 },
        { localized_name: 'grid_spacing', name: 'grid_spacing', type: 'INT', widget: { name: 'grid_spacing' }, link: null },
        { localized_name: 'XY_flip', name: 'XY_flip', type: 'COMBO', widget: { name: 'XY_flip' }, link: null },
        { localized_name: 'Y_label_orientation', name: 'Y_label_orientation', type: 'COMBO', widget: { name: 'Y_label_orientation' }, link: null },
        { localized_name: 'cache_models', name: 'cache_models', type: 'COMBO', widget: { name: 'cache_models' }, link: null },
        { localized_name: 'ksampler_output_image', name: 'ksampler_output_image', type: 'COMBO', widget: { name: 'ksampler_output_image' }, link: null }
      ],
      outputs: [
        { localized_name: 'SCRIPT', name: 'SCRIPT', type: 'SCRIPT', links: [120] }
      ],
      properties: { 'Node name for S&R': 'XY Plot' },
      widgets_values: [0, 'False', 'Horizontal', 'True', 'Images'],
      color: '#332233',
      bgcolor: '#553355',
      shape: 'box'
    },
    {
      id: 17,
      type: 'SaveImage',
      pos: [170, 640],
      size: [770, 520],
      flags: {},
      order: 16,
      mode: 0,
      inputs: [
        { localized_name: 'images', name: 'images', type: 'IMAGE', link: 121 },
        { localized_name: 'filename_prefix', name: 'filename_prefix', type: 'STRING', widget: { name: 'filename_prefix' }, link: null }
      ],
      outputs: [],
      properties: { 'Node name for S&R': 'SaveImage', cnr_id: 'comfy-core', ver: '0.3.48' },
      widgets_values: ['qwen_xy_official_hq']
    }
  ],
  links: [
    [101, 2, 0, 3, 0, 'IMAGE'],
    [102, 3, 0, 10, 2, 'IMAGE'],
    [103, 3, 0, 11, 2, 'IMAGE'],
    [104, 3, 0, 12, 0, 'IMAGE'],
    [105, 4, 0, 5, 0, 'MODEL'],
    [106, 5, 0, 6, 0, 'MODEL'],
    [107, 6, 0, 13, 0, 'MODEL'],
    [108, 7, 0, 10, 0, 'CLIP'],
    [109, 7, 0, 11, 0, 'CLIP'],
    [110, 8, 0, 10, 1, 'VAE'],
    [111, 8, 0, 11, 1, 'VAE'],
    [112, 8, 0, 12, 1, 'VAE'],
    [113, 8, 0, 13, 4, 'VAE'],
    [114, 9, 0, 10, 3, 'STRING'],
    [115, 10, 0, 13, 1, 'CONDITIONING'],
    [116, 11, 0, 13, 2, 'CONDITIONING'],
    [117, 12, 0, 13, 3, 'LATENT'],
    [118, 14, 0, 16, 1, 'XY'],
    [119, 15, 0, 16, 2, 'XY'],
    [120, 16, 0, 13, 5, 'SCRIPT'],
    [121, 13, 5, 17, 0, 'IMAGE']
  ],
  groups: [],
  config: {},
  extra: {
    ds: { scale: 0.9, offset: [980, 420] },
    frontendVersion: '1.41.16',
    workflowRendererVersion: 'LG',
    ue_links: [],
    links_added_by_ue: []
  },
  version: 0.4
};

fs.writeFileSync(target, JSON.stringify(workflow));
console.log(`Created ${target}`);
