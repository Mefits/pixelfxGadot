// Full frame-by-frame reference from the locked original PixelFX effect.
// Both packed color and additive light buffers are preserved independently.
import {writeFileSync,mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url)),src=join(root,'original','pixelfx','src');
const core=await import(pathToFileURL(join(src,'core/index.js')).href);
const mod=await import(pathToFileURL(join(src,'fx/impacts/crit-hit.js')).href);
const fx=core.createFx(mod,{x:mod.meta.origin[0],y:mod.meta.origin[1]});
const parts=[];
const frames=Math.max(1,Math.round(mod.meta.duration*mod.meta.fps)+(mod.meta.loop?0:1));
for(let i=0;i<frames;i++){
  const frame=core.createFrame(...mod.meta.size);
  fx.draw(frame);
  for(const buffer of [frame.color,frame.light])parts.push(Buffer.from(buffer.buffer,buffer.byteOffset,buffer.byteLength));
  fx.update(1/mod.meta.fps);
}
const dir=join(root,'godot/tests/fixtures');
mkdirSync(dir,{recursive:true});
writeFileSync(join(dir,'crit_hit.bin'),Buffer.concat(parts));
console.log(`Original Critical Hit fixture: ${frames} frames, ${parts.length} buffers`);
