// The Swift reader's test vectors must be what this encoder makes today.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { makeVectors, outDir } from '../tools/swift-vectors.mjs';

test('Swift test vectors match the encoder (regenerate with node tools/swift-vectors.mjs)', () => {
  const { index, photos } = makeVectors();
  assert.equal(readFileSync(new URL('vectors.json', outDir), 'utf8'), JSON.stringify(index, null, 1) + '\n');
  for (const p of photos) assert.ok(readFileSync(new URL(p.file, outDir)).equals(p.data), p.file);
});
