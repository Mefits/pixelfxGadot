// Golden frames from the immutable upstream PixelFX source; never from Native.
import {writeFileSync,mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url)),src=join(root,'original','pixelfx','src');
const core=await import(pathToFileURL(join(src,'core/index.js')).href);
const mod=await import(pathToFileURL(join(src,'fx/melee/sword-slash.js')).href);
const fx=core.createFx(mod,{x:mod.meta.origin[0],y:mod.meta.origin[1]});
const frames=Math.round(mod.meta.duration*mod.meta.fps)+1,parts=[];
for(let i=0;i<frames;i++){
  const frame=core.createFrame(mod.meta.size[0],mod.meta.size[1]);
  fx.draw(frame);
  for(const buffer of [frame.color,frame.light])parts.push(Buffer.from(buffer.buffer,buffer.byteOffset,buffer.byteLength));
  fx.update(1/mod.meta.fps);
}
const dir=join(root,'godot/tests/fixtures');
mkdirSync(dir,{recursive:true});
writeFileSync(join(dir,'sword_slash.bin'),Buffer.concat(parts));
console.log(`Original Sword Slash fixture: ${frames} frames, ${parts.length} color/light buffers`);
