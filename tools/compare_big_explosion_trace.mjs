// Compare paired Original/Native Big Explosion Painter traces.
// Run from the repository root: node tools/compare_big_explosion_trace.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const dir = join(root, 'reports/native-effects/diagnostic');
const originalPath = join(dir, 'big_explosion_original_trace.json');
const nativePath = join(dir, 'big_explosion_native_trace.json');
const outputPath = join(dir, 'big_explosion_trace_comparison.json');

function readJson(path) {
  try {
    return JSON.parse(readFileSync(path, 'utf8'));
  } catch (error) {
    throw new Error(`Cannot read valid trace JSON at ${path}: ${error.message}`);
  }
}

function flattenNative(payload) {
  if (Array.isArray(payload.records)) return payload.records;
  if (!Array.isArray(payload.cases)) throw new Error('Native trace has neither top-level records nor cases[].records');
  return payload.cases.flatMap((entry) => {
    if (!Array.isArray(entry.records)) throw new Error(`Native case ${entry.variant ?? '<unknown>'} has no records array`);
    return entry.records.map((record) => ({ ...record, variant: record.variant ?? entry.variant }));
  });
}

function validateRecords(records, label) {
  if (!Array.isArray(records)) throw new Error(`${label} trace records must be an array`);
  records.forEach((record, index) => {
    for (const field of ['variant', 'frame', 'x', 'y', 'operation', 'source_color', 'alpha', 'prior_pixel', 'after_pixel']) {
      if (record[field] === undefined || record[field] === null) throw new Error(`${label} record ${index} is missing ${field}`);
    }
    for (const field of ['tx', 'ty', 'flip', 'cs', 'sn']) {
      if (record.transform?.[field] === undefined || record.transform?.[field] === null) {
        throw new Error(`${label} record ${index} is missing transform.${field}`);
      }
    }
  });
}

function compareParticleRecords(original, native) {
  if (!Array.isArray(original) || !Array.isArray(native)) {
    throw new Error('Original and Native traces must both contain particle_records arrays');
  }
  const fields = ['variant', 'frame', 'index', 'kind', 'x', 'y', 'color', 'size', 'life', 'max', 'k', 'dust_alpha', 'delay', 'flag', 'layer'];
  const count = Math.max(original.length, native.length);
  for (let i = 0; i < count; i++) {
    const a = original[i];
    const b = native[i];
    if (!a || !b) {
      return {
        index: i,
        kind: !a ? 'missing_original_particle' : 'missing_native_particle',
        original: a ?? null,
        native: b ?? null,
      };
    }
    for (const field of fields) {
      if (!Object.is(a[field], b[field])) {
        return {
          index: i,
          variant: a.variant,
          frame: a.frame,
          particle_index: a.index,
          field,
          original: a[field] ?? null,
          native: b[field] ?? null,
          original_k: a.k,
          native_k: b.k,
          original_dust_alpha: a.dust_alpha,
          native_dust_alpha: b.dust_alpha,
        };
      }
    }
  }
  return null;
}

const pixelKey = (r) => `${r.variant}|${r.frame}|${r.x}|${r.y}`;
const transformFields = ['tx', 'ty', 'flip', 'cs', 'sn'];
const inputFields = ['operation', 'source_color', 'alpha', ...transformFields.map((field) => `transform.${field}`)];
const priorStateFields = ['prior_pixel'];
const blendResultFields = ['after_pixel'];

function fieldValue(record, field) {
  if (!field.startsWith('transform.')) return record[field];
  return record.transform?.[field.slice('transform.'.length)];
}

function sameValue(a, b) {
  // JSON data contains only scalar trace values here; Object.is also treats NaN
  // consistently should a malformed trace ever contain it.
  return Object.is(a, b);
}

function comparePixel(original, native) {
  const count = Math.max(original.length, native.length);
  for (let ordinal = 0; ordinal < count; ordinal++) {
    const a = original[ordinal];
    const b = native[ordinal];
    if (!a || !b) {
      return {
        ordinal,
        kind: !a ? 'missing_original_operation' : 'missing_native_operation',
        category: 'sequence',
        original: a ?? null,
        native: b ?? null,
      };
    }
    for (const [category, fields] of [
      ['input_or_source', inputFields],
      ['prior_state', priorStateFields],
      ['blend_result', blendResultFields],
    ]) {
      for (const field of fields) {
        const av = fieldValue(a, field);
        const bv = fieldValue(b, field);
        if (!sameValue(av, bv)) {
          return {
            ordinal,
            kind: category,
            category,
            field,
            original: av ?? null,
            native: bv ?? null,
            operation: { original: a.operation, native: b.operation },
          };
        }
      }
    }
  }
  return null;
}

const originalPayload = readJson(originalPath);
const nativePayload = readJson(nativePath);
const expectedProvenance = {
  diagnostic_run: 46249358034,
  diagnostic_repo_commit: '93ac439f9e66a6082030854566cfb11d0b4da0ea',
  original_submodule_commit: '5294518ce7c72e48b6100a744596e0acf57f2826',
  frames_rendered_per_variant: 217,
};
for (const [label, payload] of [['Original', originalPayload], ['Native', nativePayload]]) {
  for (const [field, expected] of Object.entries(expectedProvenance)) {
    if (payload[field] !== expected) throw new Error(`${label} provenance mismatch: ${field} expected ${expected}, got ${payload[field]}`);
  }
  if (!/^[0-9a-f]{40}$/.test(payload.native_repo_commit ?? '')) {
    throw new Error(`${label} provenance missing valid native_repo_commit (GITHUB_SHA)`);
  }
  if (process.env.GITHUB_SHA && payload.native_repo_commit !== process.env.GITHUB_SHA) {
    throw new Error(`${label} native_repo_commit differs from current GITHUB_SHA`);
  }
}
if (originalPayload.native_repo_commit !== nativePayload.native_repo_commit) {
  throw new Error('Original and Native traces were produced from different repository commits');
}
if (process.env.ORIGINAL_SUBMODULE_SHA && process.env.ORIGINAL_SUBMODULE_SHA !== expectedProvenance.original_submodule_commit) {
  throw new Error('Current ORIGINAL_SUBMODULE_SHA differs from the locked Original revision');
}
const provenance = { ...expectedProvenance, native_repo_commit: nativePayload.native_repo_commit };
const originalRecords = originalPayload.records;
const nativeRecords = flattenNative(nativePayload);
validateRecords(originalRecords, 'Original');
validateRecords(nativeRecords, 'Native');
const originalParticleRecords = originalPayload.particle_records;
const nativeParticleRecords = nativePayload.particle_records;
const firstParticleDifference = compareParticleRecords(originalParticleRecords, nativeParticleRecords);

const grouped = (records) => {
  const map = new Map();
  for (const record of records) {
    const key = pixelKey(record);
    if (!map.has(key)) map.set(key, []);
    map.get(key).push(record);
  }
  return map;
};

const originalGroups = grouped(originalRecords);
const nativeGroups = grouped(nativeRecords);
function targetKeys(payload) {
  if (!payload.targets || typeof payload.targets !== 'object') throw new Error('Trace payload is missing targets metadata');
  const keys = [];
  for (const [variant, frames] of Object.entries(payload.targets)) {
    for (const [frame, points] of Object.entries(frames)) {
      for (const point of points) keys.push(`${variant}|${frame}|${point[0]}|${point[1]}`);
    }
  }
  return keys;
}

const originalTargetKeys = targetKeys(originalPayload);
const nativeTargetKeys = targetKeys(nativePayload);
const originalTargetSet = new Set(originalTargetKeys);
const nativeTargetSet = new Set(nativeTargetKeys);
if (originalTargetSet.size !== 32 || nativeTargetSet.size !== 32) {
  throw new Error(`Expected 32 selected targets in each trace; Original=${originalTargetSet.size}, Native=${nativeTargetSet.size}`);
}
if (originalTargetSet.size !== nativeTargetSet.size || [...originalTargetSet].some((key) => !nativeTargetSet.has(key))) {
  throw new Error('Original and Native target coordinate sets differ; refusing an ambiguous comparison');
}
for (const [label, groups, targetSet] of [
  ['Original', originalGroups, originalTargetSet],
  ['Native', nativeGroups, nativeTargetSet],
]) {
  for (const key of groups.keys()) {
    if (!targetSet.has(key)) throw new Error(`${label} trace contains a record outside the 32 declared target keys: ${key}`);
  }
}

const allKeys = [...new Set([
  ...originalTargetKeys,
  ...nativeTargetKeys,
  ...originalGroups.keys(),
  ...nativeGroups.keys(),
])].sort((left, right) => {
  const [lv, lf, lx, ly] = left.split('|');
  const [rv, rf, rx, ry] = right.split('|');
  return lv.localeCompare(rv) || Number(lf) - Number(rf) || Number(ly) - Number(ry) || Number(lx) - Number(rx);
});

const pixelResults = allKeys.map((key) => {
  const original = originalGroups.get(key) ?? [];
  const native = nativeGroups.get(key) ?? [];
  if (original.length === 0 && native.length === 0) {
    throw new Error(`Unexercised target: ${key} has no operations in either trace`);
  }
  const [variant, frame, x, y] = key.split('|');
  return {
    variant,
    frame: Number(frame),
    x: Number(x),
    y: Number(y),
    original_operations: original.length,
    native_operations: native.length,
    first_difference: comparePixel(original, native),
  };
});

const mismatches = pixelResults.filter((pixel) => pixel.first_difference);
const categoryCounts = { input_or_source: 0, prior_state: 0, blend_result: 0, sequence: 0 };
for (const pixel of mismatches) categoryCounts[pixel.first_difference.category]++;
const summary = {
  provenance,
	selected_target_pixels: allKeys.length,
	target_pixels_compared: pixelResults.length,
  matching_pixels: pixelResults.length - mismatches.length,
  differing_pixels: mismatches.length,
  first_difference_categories: categoryCounts,
  original_records: originalRecords.length,
  native_records: nativeRecords.length,
  original_particle_records: originalParticleRecords.length,
  native_particle_records: nativeParticleRecords.length,
  particle_records_match: firstParticleDifference === null,
  first_particle_difference: firstParticleDifference,
  particle_records_by_variant: Object.fromEntries(['default', 'transformed'].map((variant) => [variant, {
    original: originalParticleRecords.filter((record) => record.variant === variant).length,
    native: nativeParticleRecords.filter((record) => record.variant === variant).length,
  }])),
  records_by_variant: Object.fromEntries(['default', 'transformed'].map((variant) => [variant, {
    original: originalRecords.filter((record) => record.variant === variant).length,
    native: nativeRecords.filter((record) => record.variant === variant).length,
  }])),
  scope: 'Only the 32 selected diagnostic coordinates; this does not establish global first divergence.',
};

const report = {
  source_files: { original: originalPath, native: nativePath },
  summary,
  pixels: pixelResults,
  particle_records: { first_difference: firstParticleDifference },
};
writeFileSync(outputPath, JSON.stringify(report, null, 2));
console.log(JSON.stringify({ output: outputPath, ...summary, first_differences: mismatches.map((pixel) => ({
  variant: pixel.variant, frame: pixel.frame, x: pixel.x, y: pixel.y, ...pixel.first_difference,
})) }));
