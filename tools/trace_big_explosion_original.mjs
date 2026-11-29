// Per-pixel write trace for the locked upstream Big Explosion implementation.
// Run from the repository root: node tools/trace_big_explosion_original.mjs
// This imports the original submodule in place and only monkeypatches Painter
// methods in this process; it never writes to the submodule.
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const src = join(root, 'original/pixelfx/src');
const core = await import(pathToFileURL(join(src, 'core/index.js')).href);
const sim = await import(pathToFileURL(join(src, 'core/sim.js')).href);
const mod = await import(pathToFileURL(join(src, 'fx/explosions/big-explosion.js')).href);
const proto = core.Painter.prototype;
const particlesProto = sim.Particles.prototype;

// Exact COLOR coordinates emitted by the diagnostic stage in run 46249358034
// (commit 93ac439). Coordinates are screen-space, zero-based, frame-local.
const targets = {
  default: {
    30: [[202,258],[208,259],[209,259],[210,259],[200,260],[209,260]],
    34: [[203,256],[202,257],[203,257],[202,258],[206,258],[206,259]],
    39: [[200,254]],
    40: [[216,258],[216,259],[216,260]],
    41: [[228,261]],
    44: [[209,257],[208,258],[209,258],[208,259]],
    49: [[252,258],[253,258]],
  },
  transformed: {
    29: [[154,255],[154,256]],
    35: [[130,249]],
    38: [[213,265],[214,265],[215,265],[213,266]],
    44: [[150,251]],
    48: [[106,245]],
  },
};

let activeVariant = '';
let activeFrame = -1;
const rows = [];
const particleRows = [];
const targetSets = Object.fromEntries(Object.entries(targets).map(([variant, frames]) => [
  variant, Object.fromEntries(Object.entries(frames).map(([frame, points]) => [
    frame, new Set(points.map(([x,y]) => `${x},${y}`)),
  ])),
]));

function trace(operation, sx, sy, color, alpha, painter, before) {
  const set = targetSets[activeVariant]?.[activeFrame];
  if (!set?.has(`${sx},${sy}`)) return;
  const after = painter.C[(sy - painter.oy) * painter.w + (sx - painter.ox)];
  rows.push({
    variant: activeVariant, frame: activeFrame, x: sx, y: sy, operation,
    source_color: Number(color) >>> 0, alpha: Number(alpha),
    prior_pixel: Number(before) >>> 0, after_pixel: Number(after) >>> 0,
    transform: { tx: painter.tx, ty: painter.ty, flip: painter.fx, cs: painter.cs, sn: painter.sn },
  });
}

const originalPut = proto.put;
const originalBlendPx = proto.blendPx;
const originalParticleDraw = particlesProto.draw;
proto.put = function(sx, sy, color, alpha = 1) {
  const i = (sy - this.oy) * this.w + (sx - this.ox);
  const before = i >= 0 && i < this.C.length ? this.C[i] : 0;
  const result = originalPut.call(this, sx, sy, color, alpha);
  trace('put', sx, sy, color, alpha, this, before);
  return result;
};
proto.blendPx = function(sx, sy, color, alpha) {
  const i = (sy - this.oy) * this.w + (sx - this.ox);
  const before = i >= 0 && i < this.C.length ? this.C[i] : 0;
  const result = originalBlendPx.call(this, sx, sy, color, alpha);
  trace('blendPx', sx, sy, color, alpha, this, before);
  return result;
};
particlesProto.draw = function(p, layer = null) {
  if (targetSets[activeVariant]?.[activeFrame] && (!layer || layer === 'back')) {
    for (let i = 0; i < this.list.length; i++) {
      const q = this.list[i];
      if (q.k !== sim.P.DUST || q.delay > 0) continue;
      const k = q.life / q.max;
      particleRows.push({
        variant: activeVariant, frame: activeFrame, index: i, kind: q.k,
        x: q.x, y: q.y, color: Number(q.col) >>> 0, size: q.size,
        life: q.life, max: q.max, k, dust_alpha: Math.pow(k, 1.3) * 0.7,
        delay: q.delay, flag: q.flag, layer: layer ?? '',
      });
    }
  }
  return originalParticleDraw.call(this, p, layer);
};

try {
  const cases = [
    { variant: 'default', options: { x: 180, y: 262 } },
    { variant: 'transformed', options: { x: 180, y: 262, seed: 37, flip: true, angle: 0.17, light: 0.7 } },
  ];
  for (const c of cases) {
    const fx = core.createFx(mod, c.options);
    for (let frame = 0; frame < 217; frame++) {
      activeVariant = c.variant;
      activeFrame = frame;
      const f = core.createFrame(...mod.meta.size);
      fx.draw(f);
      fx.update(1 / 30);
    }
  }
} finally {
  proto.put = originalPut;
  proto.blendPx = originalBlendPx;
  particlesProto.draw = originalParticleDraw;
}

const outDir = join(root, 'reports/native-effects/diagnostic');
mkdirSync(outDir, { recursive: true });
const out = join(outDir, 'big_explosion_original_trace.json');
const payload = {
  source: 'locked original/pixelfx submodule',
  diagnostic_run: 46249358034,
  diagnostic_repo_commit: '93ac439f9e66a6082030854566cfb11d0b4da0ea',
  original_submodule_commit: process.env.ORIGINAL_SUBMODULE_SHA || null,
  native_repo_commit: process.env.GITHUB_SHA || null,
  frames_rendered_per_variant: 217,
  targets,
  records: rows,
  particle_records: particleRows,
};
writeFileSync(out, JSON.stringify(payload, null, 2));
const counts = Object.fromEntries(Object.entries(targets).map(([variant, frames]) => [
  variant, { target_pixels: Object.values(frames).reduce((n, points) => n + points.length, 0), records: rows.filter(r => r.variant === variant).length },
]));
console.log(JSON.stringify({ output: out, ...counts, total_records: rows.length, particle_records: particleRows.length }));
