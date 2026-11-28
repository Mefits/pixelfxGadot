// Two simultaneous original PixelFX Critical Hits, independently seeded and mirrored.
// This proves the native renderer can compose both fighters' effects into one frame.
import {writeFileSync,mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url)),src=join(root,'original','pixelfx','src');
const core=await import(pathToFileURL(join(src,'core/index.js')).href);
const mod=await import(pathToFileURL(join(src,'fx/impacts/crit-hit.js')).href);
const left=core.createFx(mod,{x:150,y:106,seed:3});
const right=core.createFx(mod,{x:210,y:106,seed:7,flip:true});
const frames=Math.round(mod.meta.duration*mod.meta.fps)+1,parts=[];
for(let i=0;i<frames;i++){
  const frame=core.createFrame(360,136);
  left.draw(frame);
  right.draw(frame);
  for(const buffer of [frame.color,frame.light])parts.push(Buffer.from(buffer.buffer,buffer.byteOffset,buffer.byteLength));
  left.update(1/mod.meta.fps);
  right.update(1/mod.meta.fps);
}
const dir=join(root,'godot/tests/fixtures');
mkdirSync(dir,{recursive:true});
writeFileSync(join(dir,'crit_hit_multi.bin'),Buffer.concat(parts));
console.log(`Original two-fighter Critical Hit fixture: ${frames} frames, 2 seeds, ${parts.length} buffers`);
