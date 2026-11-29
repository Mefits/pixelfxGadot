// Direct port of PixelFX lightning/_lib.js and core/painter.js.
// MIT, Patch and Hugo Duprez, 2026. See LICENSE-PixelFX.txt.
// Keep double precision and operation order; compile without FP contraction.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

namespace pfx {
struct Point { double x,y; };
struct Path { std::vector<Point> pts; double w=1; };
struct Frame {
    int w,h,ox,oy;
    double tx,ty,mirror,cs,sn,fade,light_k;
    uint32_t *color,*light;
    static constexpr int bayer[16]={0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
    double to_x(double x,double y) const {return tx+x*mirror*cs-y*sn;}
    double to_y(double x,double y) const {return ty+x*mirror*sn+y*cs;}
    int cell_x(double x,double y) const {return int(std::floor(to_x(std::floor(x)+.5,std::floor(y)+.5)));}
    int cell_y(double x,double y) const {return int(std::floor(to_y(std::floor(x)+.5,std::floor(y)+.5)));}
    void put(double x,double y,uint32_t c,double a) { if(a>0)put_screen(cell_x(x,y),cell_y(x,y),c,a); }
    void put_screen(int sx,int sy,uint32_t c,double a) {
        if(!c) return;
        a*=fade;
        if(a<1 && a<=(bayer[((sy&3)<<2)|(sx&3)]+.5)/16.) return;
        int ix=sx-ox,iy=sy-oy;
        if(ix>=0&&iy>=0&&ix<w&&iy<h) color[iy*w+ix]=c;
    }
    void blend_screen(int sx,int sy,uint32_t c,double a){
        a*=fade;
        int ix=sx-ox,iy=sy-oy;
        if(!c||a<=.004||ix<0||iy<0||ix>=w||iy>=h)return;
        auto &d=color[iy*w+ix];
        double da=double((d>>24)&255)/255.,oa=a+da*(1-a),k=a/oa;
        auto ch=[&](int shift){return uint32_t(int64_t(double((c>>shift)&255)*k+double((d>>shift)&255)*(1-k)))&255;};
        d=((uint32_t(int64_t(oa*255))&255)<<24)|(ch(16)<<16)|(ch(8)<<8)|ch(0);
    }
    void line(double x,double y,double bx,double by,uint32_t c,double a){
        int sx=cell_x(x,y),sy=cell_y(x,y),ex=cell_x(bx,by),ey=cell_y(bx,by);
        int dx=std::abs(ex-sx),dy=-std::abs(ey-sy),stepx=sx<ex?1:-1,stepy=sy<ey?1:-1,err=dx+dy;
        while(true){put_screen(sx,sy,c,a);if(sx==ex&&sy==ey)break;int e2=2*err;if(e2>=dy){err+=dy;sx+=stepx;}if(e2<=dx){err+=dx;sy+=stepy;}}
    }
    void line_profile(double x,double y,double bx,double by,uint32_t c0,uint32_t c1,double cut,double fade_at){
        int sx=cell_x(x,y),sy=cell_y(x,y),ex=cell_x(bx,by),ey=cell_y(bx,by);
        int dx=std::abs(ex-sx),dy=-std::abs(ey-sy),stepx=sx<ex?1:-1,stepy=sy<ey?1:-1,err=dx+dy;
        int n=std::max(1,std::max(dx,-dy)),i=0;
        while(true){double u=double(i++)/n;put_screen(sx,sy,u<cut?c0:c1,u<fade_at?1.:1.+fade_at-u);
            if(sx==ex&&sy==ey)break;int e2=2*err;if(e2>=dy){err+=dy;sx+=stepx;}if(e2<=dx){err+=dx;sy+=stepy;}}
    }
    void circle(double x,double y,double r,uint32_t c,double a,bool soft){
        if(r<(soft?.5:.6)){if(soft)blend_screen(cell_x(x,y),cell_y(x,y),c,a);else put(x,y,c,a);return;}
        double ax=INFINITY,ay=INFINITY,bx=-INFINITY,by=-INFINITY;
        for(int j=0;j<4;++j){double lx=x+(j&1?r:-r),ly=y+(j&2?r:-r);double sx=to_x(lx,ly),sy=to_y(lx,ly);ax=std::min(ax,sx);ay=std::min(ay,sy);bx=std::max(bx,sx);by=std::max(by,sy);}
        int x0=std::max(ox,int(std::floor(ax))),x1=std::min(ox+w-1,int(std::ceil(bx))),y0=std::max(oy,int(std::floor(ay))),y1=std::min(oy+h-1,int(std::ceil(by)));
        for(int sy=y0;sy<=y1;++sy)for(int sx=x0;sx<=x1;++sx){
            double px=sx+.5,py=sy+.5;
            double dx=((px-tx)*cs+(py-ty)*sn)*mirror-x,dy=-(px-tx)*sn+(py-ty)*cs-y;
            if(dx*dx+dy*dy>r*r)continue;
            if(soft)blend_screen(sx,sy,c,a);else put_screen(sx,sy,c,a);
        }
    }
    void glow(double x,double y,double r,uint32_t c,double k) {
        if(r<1||k<=.004) return;
        double cx=to_x(x,y),cy=to_y(x,y);
        int sx0=std::max(ox,int(std::floor(cx-r))),sx1=std::min(ox+w-1,int(std::ceil(cx+r)));
        int sy0=std::max(oy,int(std::floor(cy-r))),sy1=std::min(oy+h-1,int(std::ceil(cy+r)));
        for(int sy=sy0;sy<=sy1;++sy) {
            double dy=(sy+.5-cy)/r,dy2=dy*dy;
            for(int sx=sx0;sx<=sx1;++sx) {
                double dx=(sx+.5-cx)/r,d=dx*dx+dy2;
                if(d>=1) continue;
                double f=1-std::sqrt(d);
                add_light(sx,sy,c,f*f*k);
            }
        }
    }
    void elliptical_glow(double x,double y,double rx,double ry,uint32_t c,double k) {
        if(k<=.004||rx<1.||ry<.5)return;
        double ax=INFINITY,ay=INFINITY,bx=-INFINITY,by=-INFINITY;
        for(int j=0;j<4;++j){
            double lx=(j&1)?x+rx:x-rx,ly=(j&2)?y+ry:y-ry;
            double sx=to_x(lx,ly),sy=to_y(lx,ly);
            ax=std::min(ax,sx);ay=std::min(ay,sy);bx=std::max(bx,sx);by=std::max(by,sy);
        }
        int x0=std::max(ox,int(std::floor(ax))),x1=std::min(ox+w-1,int(std::ceil(bx)));
        int y0=std::max(oy,int(std::floor(ay))),y1=std::min(oy+h-1,int(std::ceil(by)));
        for(int sy=y0;sy<=y1;++sy)for(int sx=x0;sx<=x1;++sx){
            double px=sx+.5,py=sy+.5;
            double dx=(((px-tx)*cs+(py-ty)*sn)*mirror-x)/rx;
            double dy=(-(px-tx)*sn+(py-ty)*cs-y)/ry;
            double d=dx*dx+dy*dy;
            if(d<1.){
                double f=1.-std::sqrt(d);
                add_light(sx,sy,c,f*f*k);
            }
        }
    }
    void add_light(int sx,int sy,uint32_t c,double strength) {
        strength*=fade*light_k;
        if(strength<=.004||sx<ox||sy<oy||sx>=ox+w||sy>=oy+h)return;
        auto &prior=light[(sy-oy)*w+sx-ox];
        auto channel=[&](int shift){return uint32_t(std::min(255.,double((prior>>shift)&255)+double((c>>shift)&255)*strength));};
        prior=0xff000000u|(channel(16)<<16)|(channel(8)<<8)|channel(0);
    }
    void glow_line(double x0,double y0,double x1,double y1,double r,uint32_t c,double k) {
        if(r<1||k<=.004)return;
        double ax=to_x(x0,y0),ay=to_y(x0,y0),bx=to_x(x1,y1),by=to_y(x1,y1);
        double dx=bx-ax,dy=by-ay,l2=dx*dx+dy*dy;
        if(l2==0)l2=1e-9;
        int x0s=std::max(ox,int(std::floor(std::min(ax,bx)-r))),x1s=std::min(ox+w-1,int(std::ceil(std::max(ax,bx)+r)));
        int y0s=std::max(oy,int(std::floor(std::min(ay,by)-r))),y1s=std::min(oy+h-1,int(std::ceil(std::max(ay,by)+r)));
        for(int sy=y0s;sy<=y1s;++sy)for(int sx=x0s;sx<=x1s;++sx){
            double px=sx+.5,py=sy+.5;
            double u=std::clamp(((px-ax)*dx+(py-ay)*dy)/l2,0.,1.);
            double ex=ax+dx*u-px,ey=ay+dy*u-py,d=std::sqrt(ex*ex+ey*ey)/r;
            if(d<1){double f=1-d;add_light(sx,sy,c,f*f*k);}
        }
    }
    void glow_ring(double x,double y,double radius,double r,uint32_t c,double k) {
        if(r<1||k<=.004)return;
        double cx=to_x(x,y),cy=to_y(x,y),e=radius+r;
        int x0s=std::max(ox,int(std::floor(cx-e))),x1s=std::min(ox+w-1,int(std::ceil(cx+e)));
        int y0s=std::max(oy,int(std::floor(cy-e))),y1s=std::min(oy+h-1,int(std::ceil(cy+e)));
        for(int sy=y0s;sy<=y1s;++sy)for(int sx=x0s;sx<=x1s;++sx){
            double dx=sx+.5-cx,dy=sy+.5-cy;
            double d=std::abs(std::sqrt(dx*dx+dy*dy)-radius)/r;
            if(d<1){double f=1-d;add_light(sx,sy,c,f*f*k);}
        }
    }
    void radial_profile(double cx,double cy,double r,uint32_t c,double a,double shape,bool soft) {
        if(soft&&r<.5){blend_screen(cell_x(cx,cy),cell_y(cx,cy),c,a);return;}
        if(r<=0)return;
        double ax=INFINITY,ay=INFINITY,bx=-INFINITY,by=-INFINITY;
        for(int j=0;j<4;++j){
            double lx=cx+(j&1?r:-r),ly=cy+(j&2?r:-r),sx=to_x(lx,ly),sy=to_y(lx,ly);
            ax=std::min(ax,sx);ay=std::min(ay,sy);bx=std::max(bx,sx);by=std::max(by,sy);
        }
        int x0=std::max(ox,int(std::floor(ax))),x1=std::min(ox+w-1,int(std::ceil(bx)));
        int y0=std::max(oy,int(std::floor(ay))),y1=std::min(oy+h-1,int(std::ceil(by)));
        double inner=std::max(0.,r-shape);
        for(int sy=y0;sy<=y1;++sy)for(int sx=x0;sx<=x1;++sx){
            double dx=((sx+.5-tx)*cs+(sy+.5-ty)*sn)*mirror-cx,dy=-(sx+.5-tx)*sn+(sy+.5-ty)*cs-cy;
            double d2=dx*dx+dy*dy;
            if(d2>r*r)continue;
            if(soft){double d=std::sqrt(d2)/r;blend_screen(sx,sy,c,a*(1-d*d*shape));}
            else if(d2>=inner*inner)put_screen(sx,sy,c,a);
        }
    }
    // Shared annular kernel. scan_* are local offsets from (cx,cy) and define
    // only the transformed screen AABB, exactly like Painter.each; do not
    // point-clip inverse-mapped samples back to that local rectangle.
    // radial_mode 0 is [max(0,r-width),r], 1 is a symmetric band; target 0
    // writes Color, 1 adds Light. falloff 1 uses (1-d)^2, with d measured
    // inward from the outer edge for mode 0 and from the centerline for mode 1.
    void annular(double cx,double cy,double r,double width,uint32_t c,double amount,
                 int radial_mode,int target,int falloff_mode,int angle_mask,
                 double scan_x0,double scan_y0,double scan_x1,double scan_y1) {
        if(r<=0.||width<=0.||amount<=0.)return;
        if(radial_mode<0||radial_mode>1||target<0||target>1||falloff_mode<0||falloff_mode>1||angle_mask<0||angle_mask>1)return;
        if(scan_x0>=scan_x1||scan_y0>=scan_y1)return;
        double ax=INFINITY,ay=INFINITY,bx=-INFINITY,by=-INFINITY;
        for(int j=0;j<4;++j){
            double lx=cx+((j&1)?scan_x1:scan_x0),ly=cy+((j&2)?scan_y1:scan_y0);
            double sx=to_x(lx,ly),sy=to_y(lx,ly);
            ax=std::min(ax,sx);ay=std::min(ay,sy);bx=std::max(bx,sx);by=std::max(by,sy);
        }
        int x0=std::max(ox,int(std::floor(ax))),x1=std::min(ox+w-1,int(std::ceil(bx)));
        int y0=std::max(oy,int(std::floor(ay))),y1=std::min(oy+h-1,int(std::ceil(by)));
        const double inner=std::max(0.,r-width);
        for(int sy=y0;sy<=y1;++sy)for(int sx=x0;sx<=x1;++sx){
            double dx=((sx+.5-tx)*cs+(sy+.5-ty)*sn)*mirror-cx;
            double dy=-(sx+.5-tx)*sn+(sy+.5-ty)*cs-cy;
            double d=0.;
            if(radial_mode==0){
                double d2=dx*dx+dy*dy;
                if(d2>r*r||d2<inner*inner)continue;
                if(falloff_mode==1)d=(r-std::sqrt(d2))/width;
            }else{
                double adx=std::abs(dx),ady=std::abs(dy),hi=std::max(adx,ady);
                double distance=0.;
                if(hi!=0.){double lo=std::min(adx,ady),ratio=lo/hi;distance=hi*std::sqrt(1.+ratio*ratio);}
                d=std::abs(distance-r)/width;
                if(d>=1.)continue;
            }
            if(angle_mask==1&&std::sin(std::atan2(dy,dx))>0.)continue;
            double strength=amount;
            if(falloff_mode==1){double f=1.-d;strength=f*f*amount;}
            if(target==0)put_screen(sx,sy,c,strength);
            else add_light(sx,sy,c,strength);
        }
    }
    // core/sim.js crystal: iterate LOCAL integer cells, then use the same
    // transformed dot as the reference. Screen-space inverse sampling changes
    // coverage and overwrite order under rotation and must not be used here.
    void crystal(double x,double base,double height,double width,double lean,double alpha,bool white,double glint,int n,const uint32_t *ramp) {
        if(height<1.5||n<6)return;
        const double top=base-height,ridge0=x-width*.14;
        auto inside=[&](int px,int py){
            double u=(base-(py+.5))/height;
            return u>=0&&u<=1&&std::abs(px+.5-(x+lean*u))<=width/2*(1-u)+.35;
        };
        auto C=[&](int i){return ramp[std::max(0,n-1-i)];};
        int x0=int(std::floor(x-width/2-std::abs(lean)-2));
        int x1=int(std::ceil(x+width/2+std::abs(lean)+2));
        int y0=int(std::floor(top))-1,y1=int(std::ceil(base));
        for(int py=y0;py<y1;++py)for(int px=x0;px<=x1;++px){
            if(!inside(px,py)){
                if(inside(px-1,py)||inside(px+1,py)||inside(px,py+1)||(inside(px,py-1)&&py<base-1))
                    put(px,py,ramp[0],alpha);
                continue;
            }
            if(white){put(px,py,0xffffffffu,alpha);continue;}
            double u=(base-(py+.5))/height,rx=ridge0+(x+lean-ridge0)*u,c=x+lean*u,hw=width/2*(1-u)+.35,fx=px+.5;
            uint32_t col;
            if(u>.9)col=0xffffffffu;
            else if(std::abs(fx-rx)<.55)col=C(1);
            else if(fx<rx)col=fx-(c-hw)<1?C(1):((fx-(c-hw))/std::max(1.,rx-(c-hw))>.55?C(2):C(3));
            else col=c+hw-fx<1.2?C(std::min(n-2,6)):((fx-rx)/std::max(1.,c+hw-rx)>.5?C(5):C(4));
            if(glint>=0&&fx<=rx+.6){
                double g=std::abs(u-glint);
                if(g<.05)col=0xffffffffu;
                else if(g<.1)col=C(1);
            }
            put(px,py,col,alpha);
        }
    }
    // Shared organic fire/smoke lobe (9 fire + 5 smoke ramp entries).
    // Keep the source's scan order and inverse transform for rotated frames.
    void lobe(double x,double y,double radius,double fire,double glow_k,double alpha,double z,int dark,const uint32_t *fr,const uint32_t *sm) {
        if(radius<.7||alpha<=.01)return;
        const int back=z<-.35?1:0;
        const double rim=1.-std::min(.35,1.6/radius);
        const double seam=1.-std::min(.3,1.3/radius);
        const double soft=.55+.4*(1.-std::min(1.,alpha));
        auto pixel=[&](double lx,double ly,int sx,int sy){
            double dx=(lx-x)/radius,dy=(ly-y)/radius,d2=dx*dx+dy*dy;
            if(d2>1.)return;
            double d=std::sqrt(d2),nz=std::sqrt(1.-d2);
            double sky=-.5*dx-.66*dy+.56*nz;
            double v=fire*(1.32-.78*d)+.14*sky*fire;
            uint32_t c=0;double k=0.;bool solid=false;
            if(v>.44){
                int i=std::min(6,std::max(0,int(std::floor((1.3-v)*8*.78))));
                if(d>seam)i=std::min(6,std::max(4,i+2));
                else if(d>seam-.22)i=std::min(6,i+1);
                c=fr[i];k=.05*fire;solid=true;
            }else{
                double g=glow_k*(.82*dy+.3*nz);
                if(g>.45){c=fr[g>.66?4:5];k=.1*glow_k;}
                else if(g>.3)c=fr[6];
                else if(g>.2)c=fr[7];
                else{
                    double s=sky*.5+.5;
                    int si=s>.8?0:(s>.62?1:(s>.42?2:(s>.22?3:4)));
                    c=sm[std::min(4,si+back+dark)];
                }
            }
            blend_screen(sx,sy,c,alpha*(solid||d<=rim?1.:soft));
            if(k>0.)add_light(sx,sy,c,k);
        };
        if(sn!=0.||cs!=1.){
            double ax=INFINITY,ay=INFINITY,bx=-INFINITY,by=-INFINITY;
            for(int j=0;j<4;++j){
                double lx=x+((j&1)?radius:-radius),ly=y+((j&2)?radius:-radius);
                double sx=to_x(lx,ly),sy=to_y(lx,ly);
                ax=std::min(ax,sx);ay=std::min(ay,sy);bx=std::max(bx,sx);by=std::max(by,sy);
            }
            int x0=std::max(ox,int(std::floor(ax))),x1=std::min(ox+w-1,int(std::ceil(bx)));
            int y0=std::max(oy,int(std::floor(ay))),y1=std::min(oy+h-1,int(std::ceil(by)));
            for(int sy=y0;sy<=y1;++sy)for(int sx=x0;sx<=x1;++sx){
                double px=sx+.5,py=sy+.5;
                double lx=((px-tx)*cs+(py-ty)*sn)*mirror;
                double ly=-(px-tx)*sn+(py-ty)*cs;
                pixel(lx,ly,sx,sy);
            }
            return;
        }
        double ax=tx+(x-radius)*mirror,bx=tx+(x+radius)*mirror;
        int sx0=std::max(ox,int(std::floor(std::min(ax,bx))));
        int sx1=std::min(ox+w-1,int(std::ceil(std::max(ax,bx))));
        int sy0=std::max(oy,int(std::floor(ty+y-radius)));
        int sy1=std::min(oy+h-1,int(std::ceil(ty+y+radius)));
        for(int sy=sy0;sy<=sy1;++sy){
            double ly=sy+.5-ty,q=(ly-y)/radius;
            if(q*q>=1.)continue;
            double hw=radius*std::sqrt(1.-q*q),cx=tx+x*mirror;
            int left=std::max(sx0,int(std::floor(cx-hw-.5)));
            int right=std::min(sx1,int(std::ceil(cx+hw)));
            for(int sx=left;sx<=right;++sx)pixel((sx+.5-tx)*mirror,ly,sx,sy);
        }
    }
    void crescent(double cx,double cy,double radius,double width,double angle_start,double span,double direction,double age,double scale_y,double rotation,int ramp_size,const uint32_t *ramp) {
        if(std::abs(span)<.02||width<.3||ramp_size<2||scale_y<=0)return;
        double ca=std::cos(rotation),sa=std::sin(rotation),bounds=radius+2.;
        double ax=INFINITY,ay=INFINITY,bx=-INFINITY,by=-INFINITY;
        for(int j=0;j<4;++j){
            double lx=cx+(j&1?bounds:-bounds),ly=cy+(j&2?bounds:-bounds);
            double sx=to_x(lx,ly),sy=to_y(lx,ly);
            ax=std::min(ax,sx);ay=std::min(ay,sy);bx=std::max(bx,sx);by=std::max(by,sy);
        }
        int x0=std::max(ox,int(std::floor(ax))),x1=std::min(ox+w-1,int(std::ceil(bx)));
        int y0=std::max(oy,int(std::floor(ay))),y1=std::min(oy+h-1,int(std::ceil(by)));
        constexpr double TAU=6.283185307179586476925286766559;
        for(int sy=y0;sy<=y1;++sy)for(int sx=x0;sx<=x1;++sx){
            double px=sx+.5,py=sy+.5;
            double dx=((px-tx)*cs+(py-ty)*sn)*mirror-cx;
            double dy=-(px-tx)*sn+(py-ty)*cs-cy;
            double lx=dx*ca+dy*sa,ly=(-dx*sa+dy*ca)/scale_y;
            double r=std::hypot(lx,ly);
            if(r>radius+.5||r<radius-width-1.)continue;
            double u=std::fmod(direction*(std::atan2(ly,lx)-angle_start),TAU);
            if(u<0)u+=TAU;
            if(u>span)continue;
            double v=u/span,w=width*std::pow(std::sin(3.1415926535897932384626433832795*std::pow(v,2.2)),.6);
            if(w<.35)continue;
            double q=(radius-r)/w;
            if(q<0||q>1)continue;
            int ci=(q<.22&&age<.5)?0:int(std::floor(q*(ramp_size-1)*.75+age*2.4-v*.8+.4+.5));
            ci=std::clamp(ci,0,ramp_size-1);
            put_screen(sx,sy,ramp[ramp_size-1-ci],std::min(1.,v/.4));
        }
    }
};
struct Options {double light=.5,a=1,core=0,up_to=1,min_y=0; bool hero=false,limit=false,has_min_y=false;};
class Raster {
    static constexpr int N=1024,H=512;
    std::vector<uint8_t> grid=std::vector<uint8_t>(N*N);
    std::vector<int> hits;
    void mark(double x,double y,uint8_t level) {
        int X=int(std::floor(x))+H,Y=int(std::floor(y))+H;
        if(X<0||Y<0||X>=N||Y>=N) return;
        int i=Y*N+X;
        if(!grid[i]) hits.push_back(i);
        grid[i]=std::max(grid[i],level);
    }
    void stamp(double x,double y,double r,uint8_t level) {
        if(r<=.5){mark(std::floor(x+.5),std::floor(y+.5),level);return;}
        double r2=r*r;
        for(int py=int(std::floor(y-r));py<=int(std::ceil(y+r));++py){
            double dy=py+.5-y;
            for(int px=int(std::floor(x-r));px<=int(std::ceil(x+r));++px){
                double dx=px+.5-x;
                if(dx*dx+dy*dy<=r2)mark(px,py,level);
            }
        }
    }
    template<class Fn> void walk(const std::vector<Point>& pts,size_t n,Fn fn){
        for(size_t i=0;i+1<n;++i){
            double ax=pts[i].x,ay=pts[i].y,bx=pts[i+1].x,by=pts[i+1].y;
            double dx=bx-ax,dy=by-ay,l=std::max(1.,std::sqrt(dx*dx+dy*dy));
            for(double d=0;d<=l;d+=.5)fn(ax+dx*d/l,ay+dy*d/l);
        }
    }
    void flush(Frame& f,const uint32_t cols[4],const double alpha[4]){
        for(int i:hits){int v=grid[i];grid[i]=0;f.put(i%N-H,i/N-H,cols[v-1],alpha[v-1]);}
        hits.clear();
    }
public:
    Raster(){hits.reserve(8192);}
    void stroke(Frame& f,const std::vector<Path>& paths,double k,const uint32_t* C,double s,const Options& o){
        if(k<=.02)return;
        for(auto& q:paths){
            bool trunk=q.w>=1;
            if(!trunk&&k<.5)continue;
            double rh=(trunk?(k>.6?2.1:1.6):1.1)*s,rb=(trunk?(k>.6?1.3:.8):.5)*s;
            size_t n=q.pts.size();
            if(o.limit&&trunk)n=std::min(n,size_t(std::max(2.,std::ceil(n*o.up_to))));
            walk(q.pts,n,[&](double x,double y){
                stamp(x,y,rh,1);stamp(x,y,rb,trunk?3:2);
                if(trunk&&k>.3){if(o.core!=0)stamp(x,y,o.core,4);else mark(x,y,4);}
            });
            for(size_t i=0;i+1<n;i+=3)if(!o.has_min_y||q.pts[i].y>o.min_y)
                f.glow(q.pts[i].x,q.pts[i].y,(trunk?14.:7.)*s,C[4],o.light*k*q.w);
        }
        uint32_t cols[4]={o.hero?C[3]:C[2],o.hero?C[6]:C[4],o.hero?C[7]:C[5],C[7]};
        double alpha[4]={o.a,o.a,o.a,o.a};flush(f,cols,alpha);
    }
    void crackle(Frame& f,const std::vector<Path>& paths,double k,const uint32_t* C,double glow_k,double a){
        if(k<=.02)return;
        for(auto& q:paths){
            bool thick=q.w>=1;
            walk(q.pts,q.pts.size(),[&](double x,double y){
                if(k>.45&&thick){mark(x+1.5,y,1);mark(x-1.5,y,1);mark(x,y+1.5,1);mark(x,y-1.5,1);}
                if(k>.25&&(thick||q.w>.4)){mark(x+1,y,2);mark(x,y+1,2);}
                mark(x,y,thick&&k>.3?4:3);
            });
            for(size_t i=0;i+1<q.pts.size();i+=3)f.glow(q.pts[i].x,q.pts[i].y,(thick?9.:5.)*(.5+k*.5),C[4],glow_k*k*q.w);
        }
        uint32_t cols[4]={C[3],C[5],C[5],C[7]};
        double alpha[4]={std::min(1.,(k-.45)*1.6)*a,a,a,a};flush(f,cols,alpha);
    }
};
}
