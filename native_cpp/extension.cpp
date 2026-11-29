// Godot adapter for the independent C++ kernel.
#include "body_extension.hpp"
#include "aura_extension.hpp"
#include "kernel.hpp"
#ifdef PFX_ORIGINAL
#include "original.hpp"
#endif
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <algorithm>
#include <cstdint>
#include <cstring>
using namespace godot;
class PixelFXRaster : public RefCounted {
    GDCLASS(PixelFXRaster, RefCounted)
    pfx::Raster raster;
    static bool valid_config(const PackedFloat64Array &cfg,int &w,int &h){
        if(cfg.size()!=11)return false;
        for(int i=0;i<cfg.size();++i)if(!std::isfinite(cfg[i])||std::abs(cfg[i])>16384)return false;
        if(std::floor(cfg[0])!=cfg[0]||std::floor(cfg[1])!=cfg[1]||std::floor(cfg[2])!=cfg[2]||std::floor(cfg[3])!=cfg[3])return false;
        w=int(cfg[0]);h=int(cfg[1]);
        if(w<=0||h<=0||w>4096||h>4096)return false;
        if(std::abs(std::abs(cfg[6])-1.)>1e-9||std::abs(cfg[7])>1.000001||std::abs(cfg[8])>1.000001)return false;
        if(std::abs(cfg[7]*cfg[7]+cfg[8]*cfg[8]-1.)>1e-3)return false;
        return cfg[9]>=0.&&cfg[9]<=8.&&cfg[10]>=0.&&cfg[10]<=8.;
    }
    static bool valid_commands(const PackedFloat64Array &cmd){
        if(cmd.size()>20*131072)return false;
        const double *v=cmd.ptr();
        for(int64_t i=0;i<cmd.size();){
            if(!std::isfinite(v[i])||std::floor(v[i])!=v[i]||v[i]<0||v[i]>15)return false;
            int op=int(v[i]),stride=op==15?16:(op==13?24:(op==8?20:(op==12?18:(op==11?12:8))));
            if(i+stride>cmd.size())return false;
            for(int j=1;j<stride;++j)if(!std::isfinite(v[i+j]))return false;
            for(int j=1;j<=4;++j)if(std::abs(v[i+j])>16384)return false;
            if(op==15){
                if(v[i+3]<=0||v[i+3]>1024||v[i+4]<=0||v[i+4]>1024)return false;
                if(v[i+5]<0||v[i+5]>4294967295.||std::floor(v[i+5])!=v[i+5]||v[i+6]<0||v[i+6]>8)return false;
                for(int j=7;j<=10;++j)if(v[i+j]<0||v[i+j]>1||std::floor(v[i+j])!=v[i+j])return false;
                for(int j=11;j<=14;++j)if(std::abs(v[i+j])>16384)return false;
                if(v[i+11]>=v[i+13]||v[i+12]>=v[i+14]||v[i+15]!=0)return false;
            }else if(op==13){
                if(v[i+3]<.7||v[i+3]>1024||v[i+4]<0||v[i+4]>8||v[i+5]<0||v[i+5]>8||v[i+6]<0||v[i+6]>8)return false;
                if(std::abs(v[i+7])>16384||v[i+8]<0||v[i+8]>2||std::floor(v[i+8])!=v[i+8]||v[i+9]!=0)return false;
                for(int j=10;j<24;++j)if(v[i+j]<0||v[i+j]>4294967295.||std::floor(v[i+j])!=v[i+j])return false;
            }else if(op==12){
                if(v[i+3]<=0||v[i+3]>1024||v[i+4]<=0||v[i+4]>1024||std::abs(v[i+5])>1024)return false;
                if(v[i+6]<0||v[i+6]>8||(v[i+7]!=0&&v[i+7]!=1)||v[i+8]<-1||v[i+8]>1)return false;
                if(v[i+9]<6||v[i+9]>8||std::floor(v[i+9])!=v[i+9])return false;
                for(int j=10;j<18;++j)if(v[i+j]<0||v[i+j]>4294967295.||std::floor(v[i+j])!=v[i+j])return false;
            }else if(op==11){
                if(v[i+5]<0||v[i+5]>4294967295.||std::floor(v[i+5])!=v[i+5]||v[i+6]<0||v[i+6]>4294967295.||std::floor(v[i+6])!=v[i+6]||v[i+7]<0||v[i+7]>1.1||v[i+8]<0||v[i+8]>1.1)return false;
            }else if(op==8){
				if(v[i+3]<=0||v[i+3]>1024||v[i+4]<.3||v[i+4]>1024||v[i+5]<2||v[i+5]>8||std::floor(v[i+5])!=v[i+5])return false;
				if(std::abs(v[i+6])>16384||v[i+7]<.02||v[i+7]>6.283185307179586||std::abs(std::abs(v[i+8])-1.)>1e-9||v[i+9]<0||v[i+9]>1||v[i+10]<=0||v[i+10]>10||std::abs(v[i+11])>16384)return false;
                for(int j=12;j<20;++j)if(v[i+j]<0||v[i+j]>4294967295.||std::floor(v[i+j])!=v[i+j])return false;
            }else{
                if(v[i+5]<0||v[i+5]>4294967295.||std::floor(v[i+5])!=v[i+5])return false;
                if(op<=2&&(v[i+6]<0||v[i+6]>8))return false;
                if(op>=3&&op<=5&&(v[i+3]<0||v[i+3]>1024||v[i+6]<0||v[i+6]>8))return false;
                if(op==6&&(v[i+6]<0||v[i+6]>1024||v[i+7]<0||v[i+7]>8))return false;
                if(op==7&&(v[i+3]<0||v[i+3]>1024||v[i+4]<0||v[i+4]>1024||v[i+6]<0||v[i+6]>8))return false;
                if(op==9&&(v[i+3]<0||v[i+3]>1024||v[i+4]<0||v[i+4]>1||v[i+6]<0||v[i+6]>8))return false;
                if(op==10&&(v[i+3]<0||v[i+3]>1024||v[i+4]<0||v[i+4]>1024||v[i+6]<0||v[i+6]>8))return false;
                if(op==14&&(v[i+3]<1||v[i+3]>1024||v[i+4]<.5||v[i+4]>1024||v[i+6]<0||v[i+6]>8||v[i+7]!=0))return false;
            }
            i+=stride;
        }
        return true;
    }
    static void apply_commands(pfx::Frame &f,const PackedFloat64Array &cmd){
        const double *v=cmd.ptr();
        for(int64_t i=0;i<cmd.size();){
            if(int(v[i])==15){
                f.annular(v[i+1],v[i+2],v[i+3],v[i+4],uint32_t(v[i+5]),v[i+6],int(v[i+7]),int(v[i+8]),int(v[i+9]),int(v[i+10]),v[i+11],v[i+12],v[i+13],v[i+14]);
                i+=16;continue;
            }
            if(int(v[i])==13){
                uint32_t fr[9],sm[5];
                for(int j=0;j<9;++j)fr[j]=uint32_t(v[i+10+j]);
                for(int j=0;j<5;++j)sm[j]=uint32_t(v[i+19+j]);
                f.lobe(v[i+1],v[i+2],v[i+3],v[i+4],v[i+5],v[i+6],v[i+7],int(v[i+8]),fr,sm);
                i+=24;continue;
            }
            if(int(v[i])==12){
                uint32_t ramp[8];for(int j=0;j<8;++j)ramp[j]=uint32_t(v[i+10+j]);
                f.crystal(v[i+1],v[i+2],v[i+3],v[i+4],v[i+5],v[i+6],v[i+7]==1,v[i+8],int(v[i+9]),ramp);
                i+=18;continue;
            }
            if(int(v[i])==11){
                f.line_profile(v[i+1],v[i+2],v[i+3],v[i+4],uint32_t(v[i+5]),uint32_t(v[i+6]),v[i+7],v[i+8]);
                i+=12;continue;
            }
            if(int(v[i])==8){
                uint32_t ramp[8];for(int j=0;j<8;++j)ramp[j]=uint32_t(v[i+12+j]);
                f.crescent(v[i+1],v[i+2],v[i+3],v[i+4],v[i+6],v[i+7],v[i+8],v[i+9],v[i+10],v[i+11],int(v[i+5]),ramp);
                i+=20;continue;
            }
            double x=v[i+1],y=v[i+2],u=v[i+3],z=v[i+4],a=v[i+6];uint32_t c=uint32_t(v[i+5]);
            switch(int(v[i])){
              case 0:f.put(x,y,c,a);break;
              case 1:f.blend_screen(f.cell_x(x,y),f.cell_y(x,y),c,a);break;
              case 2:f.line(x,y,u,z,c,a);break;
              case 3:f.glow(x,y,u,c,a);break;
              case 4:f.circle(x,y,u,c,a,false);break;
              case 5:f.circle(x,y,u,c,a,true);break;
              case 6:f.glow_line(x,y,u,z,a,c,v[i+7]);break;
              case 7:f.glow_ring(x,y,u,z,c,a);break;
              case 9:f.radial_profile(x,y,u,c,a,z,true);break;
              case 10:f.radial_profile(x,y,u,c,a,z,false);break;
              case 14:f.elliptical_glow(x,y,u,z,c,a);break;
            }
            i+=8;
        }
    }
protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("render_batch","color","light","config","commands"), &PixelFXRaster::render_batch);
        ClassDB::bind_method(D_METHOD("render_batch_many","color","light","configs","command_sets"), &PixelFXRaster::render_batch_many);
        ClassDB::bind_method(D_METHOD("render_bolt","color","light","config","paths","palette","power","scale","options","crackle"), &PixelFXRaster::render_bolt);
        ClassDB::bind_method(D_METHOD("add_light_scaled","frame","light","width","height","scale"), &PixelFXRaster::add_light_scaled);
    }
public:
    PackedByteArray add_light_scaled(PackedByteArray frame,PackedInt32Array light,int width,int height,int scale){
        if(width<=0||height<=0||width>4096||height>4096||scale<1||scale>4)return PackedByteArray();
        const int64_t count=int64_t(width)*height;
        const int64_t output_bytes=count*scale*scale*4;
        if(light.size()!=count||frame.size()!=output_bytes)return PackedByteArray();
        uint8_t *dst=frame.ptrw();
        const int32_t *src=light.ptr();
        for(int y=0;y<height;++y)for(int x=0;x<width;++x){
            uint32_t value=uint32_t(src[y*width+x]);
            uint8_t red=uint8_t(value&255u),green=uint8_t((value>>8)&255u),blue=uint8_t((value>>16)&255u);
            if((uint32_t(red)+uint32_t(green)+uint32_t(blue))==0u)continue;
            for(int dy=0;dy<scale;++dy)for(int dx=0;dx<scale;++dx){
                int64_t at=((int64_t(y)*scale+dy)*(int64_t(width)*scale)+(int64_t(x)*scale+dx))*4;
                dst[at]=uint8_t(std::min(255,int(dst[at])+int(red)));
                dst[at+1]=uint8_t(std::min(255,int(dst[at+1])+int(green)));
                dst[at+2]=uint8_t(std::min(255,int(dst[at+2])+int(blue)));
                dst[at+3]=255;
            }
        }
        return frame;
    }

    Array render_batch(PackedInt32Array color,PackedInt32Array light,PackedFloat64Array cfg,PackedFloat64Array cmd){
        int w=0,h=0;if(!valid_config(cfg,w,h)||!valid_commands(cmd)||color.size()!=int64_t(w)*h||light.size()!=color.size())return Array();
        pfx::Frame f{w,h,int(cfg[2]),int(cfg[3]),cfg[4],cfg[5],cfg[6],cfg[7],cfg[8],cfg[9],cfg[10],reinterpret_cast<uint32_t*>(color.ptrw()),reinterpret_cast<uint32_t*>(light.ptrw())};
        apply_commands(f,cmd);
        Array out;out.append(color);out.append(light);return out;
    }
    Array render_batch_many(PackedInt32Array color,PackedInt32Array light,Array configs,Array command_sets){
        if(configs.is_empty()||configs.size()!=command_sets.size()||configs.size()>64)return Array();
        PackedFloat64Array first=configs[0];int w=0,h=0;
        if(!valid_config(first,w,h)||color.size()!=int64_t(w)*h||light.size()!=color.size())return Array();
        int64_t total=0;
        for(int i=0;i<configs.size();++i){
            PackedFloat64Array cfg=configs[i],cmd=command_sets[i];int gw=0,gh=0;
            if(!valid_config(cfg,gw,gh)||gw!=w||gh!=h||!valid_commands(cmd))return Array();
            total+=cmd.size();if(total>20*131072)return Array();
        }
        // Detach the two packed buffers only once, then change just the transform
        // for each ordered effect group. This is the multi-fighter hot path.
        pfx::Frame f{w,h,int(first[2]),int(first[3]),first[4],first[5],first[6],first[7],first[8],first[9],first[10],reinterpret_cast<uint32_t*>(color.ptrw()),reinterpret_cast<uint32_t*>(light.ptrw())};
        for(int i=0;i<configs.size();++i){
            PackedFloat64Array cfg=configs[i],cmd=command_sets[i];
            f.ox=int(cfg[2]);f.oy=int(cfg[3]);f.tx=cfg[4];f.ty=cfg[5];f.mirror=cfg[6];f.cs=cfg[7];f.sn=cfg[8];f.fade=cfg[9];f.light_k=cfg[10];
            apply_commands(f,cmd);
        }
        Array out;out.append(color);out.append(light);return out;
    }
    Array render_bolt(PackedInt32Array color,PackedInt32Array light,PackedFloat64Array cfg,Array paths,Array palette,double k,double s,Dictionary opts,bool crackle){
        int w=0,h=0;if(!valid_config(cfg,w,h)||palette.size()<8||color.size()!=int64_t(w)*h||light.size()!=color.size())return Array();
        if(!std::isfinite(k)||!std::isfinite(s)||s<=0||s>32)return Array();
        std::vector<pfx::Path> converted; converted.reserve(paths.size());
        size_t points=0;
        for(int i=0;i<paths.size();++i){
            Dictionary q=paths[i];Array pts=q["pts"];pfx::Path path;path.w=double(q["w"]);
            if(!std::isfinite(path.w)||path.w<0||path.w>1)return Array();
            points+=pts.size();if(points>65536)return Array();
            path.pts.reserve(pts.size());
            for(int j=0;j<pts.size();++j){Array pt=pts[j];if(pt.size()!=2)return Array();double x=pt[0],y=pt[1];if(!std::isfinite(x)||!std::isfinite(y)||std::abs(x)>4096||std::abs(y)>4096)return Array();path.pts.push_back({x,y});}
            converted.push_back(std::move(path));
        }
        uint32_t C[8];for(int i=0;i<8;++i)C[i]=uint32_t(int64_t(palette[i]));
        pfx::Options o;
        o.light=double(opts.get("light",.5));o.a=double(opts.get("a",1.));o.core=double(opts.get("core",0.));o.hero=bool(opts.get("hero",false));o.limit=opts.has("upTo");o.up_to=double(opts.get("upTo",1.));o.has_min_y=opts.has("minY");o.min_y=double(opts.get("minY",0.));
        if(!std::isfinite(o.light)||!std::isfinite(o.a)||!std::isfinite(o.core)||!std::isfinite(o.up_to)||!std::isfinite(o.min_y)||o.core<0||o.core>64||o.up_to>1||o.up_to<0)return Array();
        // int32_t and its corresponding unsigned type may alias in C++.
        pfx::Frame f{w,h,int(cfg[2]),int(cfg[3]),cfg[4],cfg[5],cfg[6],cfg[7],cfg[8],cfg[9],cfg[10],reinterpret_cast<uint32_t*>(color.ptrw()),reinterpret_cast<uint32_t*>(light.ptrw())};
        if(crackle)raster.crackle(f,converted,k,C,o.light,o.a);else raster.stroke(f,converted,k,C,s,o);
        Array out;out.append(color);out.append(light);return out;
    }
};
void init(ModuleInitializationLevel level){
    if(level!=MODULE_INITIALIZATION_LEVEL_SCENE)return;
    GDREGISTER_CLASS(PixelFXRaster);
    GDREGISTER_CLASS(PixelFXBodyRaster);
    GDREGISTER_CLASS(PixelFXAuraRaster);
#ifdef PFX_ORIGINAL
    GDREGISTER_CLASS(PixelFXOriginal);
#endif
}
void uninit(ModuleInitializationLevel){}
extern "C" GDExtensionBool GDE_EXPORT pixelfx_init(GDExtensionInterfaceGetProcAddress p,GDExtensionClassLibraryPtr l,GDExtensionInitialization *i){
    GDExtensionBinding::InitObject obj(p,l,i);obj.register_initializer(init);obj.register_terminator(uninit);obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);return obj.init();
}
