// Independent golden data: locked original PixelFX, not the native implementation.
import {mkdirSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url));
const src=join(root,'original/pixelfx/src');
const core=await import(pathToFileURL(join(src,'core/index.js')).href);
const dir=join(root,'godot/tests/fixtures/native_effects');
mkdirSync(dir,{recursive:true});
const cases=[];
for(const [id,name] of [['melee/sword-slash','sword_slash'],['impacts/blunt-hit','blunt_hit'],['arcane/arcane-beam','arcane_beam'],['impacts/crit-hit','crit_hit'],['ice/frost-nova','frost_nova'],['explosions/small-explosion','small_explosion'],['explosions/big-explosion','big_explosion']]){
  const mod=await import(pathToFileURL(join(src,'fx',id+'.js')).href);
  const {size,origin,fps,duration,loop}=mod.meta;
  for(const variant of (['frost_nova','small_explosion'].includes(name)?['default','transformed','resized']:['default','transformed'])){
    const options={x:origin[0],y:origin[1],...(variant==='default'?{}:{seed:37,flip:true,angle:0.17,light:0.7})};
    if(variant==='resized') Object.assign(options,{seed:19,flip:false,angle:-0.12,light:0.85,...(name==='frost_nova'?{reach:76}:{size:0.75})});
    const key=name+'_'+variant;
    const frames=Math.round(duration*fps)+(loop?0:1);
    const fx=core.createFx(mod,options),parts=[];
    for(let i=0;i<frames;i++){
      const f=core.createFrame(...size);
      fx.draw(f);
      for(const b of [f.color,f.light])parts.push(Buffer.from(b.buffer,b.byteOffset,b.byteLength));
      fx.update(1/fps);
    }
    writeFileSync(join(dir,key+'.bin'),Buffer.concat(parts));
    cases.push({key,id,name,size,origin,fps,duration,loop,frames,options,variant});
  }
}
writeFileSync(join(dir,'manifest.json'),JSON.stringify({upstream:'5294518ce7c72e48b6100a744596e0acf57f2826',cases},null,2));
console.log('Original independent native-effect fixtures:',cases.map(c=>c.key+': '+c.frames).join(', '));
