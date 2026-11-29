#include "../aura_kernel.hpp"
#include <cassert>
#include <iostream>
#include <vector>

static void compare_workspace(const aura002::Config &q,const std::vector<uint8_t> &base,
                              const std::vector<uint8_t> &body,const std::vector<int32_t> &seed,
                              const std::vector<int32_t> &detail,const std::vector<int32_t> &impact,aura002::Workspace &full,
                              aura002::Workspace &reuse){
    auto reference=base;
    auto optimized=base;
    auto frame_only=base;
    std::vector<int32_t> color(seed.size(),0),light(seed.size(),0);
    std::vector<int32_t> color2(seed.size(),0),light2(seed.size(),0);
    full.full_clear=true;
    reuse.full_clear=false;
    aura002::render(q,reference.data(),body.data(),seed.data(),detail.data(),impact.data(),full,color.data(),light.data());
    aura002::render(q,optimized.data(),body.data(),seed.data(),detail.data(),impact.data(),reuse,color2.data(),light2.data());
    aura002::render(q,frame_only.data(),body.data(),seed.data(),detail.data(),impact.data(),reuse,nullptr,nullptr);
    assert(reference==optimized&&reference==frame_only);
    assert(color==color2&&light==light2);
}

int main(){
    aura002::Workspace full,reuse;

    aura002::Config q1{40,40,3,30,30,20,30,30,15.,1.,13.,0.,2.3,.15};
    std::vector<uint8_t> frame1(40*40*9*4,32),body1(30*30*4,0);
    for(int i=0;i<30*30;++i)body1[i*4+3]=255;
    for(size_t i=3;i<frame1.size();i+=4)frame1[i]=255;
    std::vector<int32_t> seed1(1600,0),detail1(1600,0);
    std::vector<int32_t> impact1(1600,0);
    seed1[14*40+20]=-1;detail1[14*40+20]=-1;
    impact1[15*40+20]=int32_t(0xff4db8ffu);
    compare_workspace(q1,frame1,body1,seed1,detail1,impact1,full,reuse);

    auto hit=frame1,block=frame1,parry=frame1;
    auto block_impact=impact1,parry_impact=impact1;
    block_impact[15*40+20]=int32_t(0xffffc864u);
    parry_impact[15*40+20]=int32_t(0xffce70ffu);
    std::vector<int32_t> debug_color(1600,0),debug_light(1600,0);
    aura002::render(q1,hit.data(),body1.data(),seed1.data(),detail1.data(),impact1.data(),reuse,debug_color.data(),debug_light.data());
    std::fill(debug_color.begin(),debug_color.end(),0);std::fill(debug_light.begin(),debug_light.end(),0);
    aura002::render(q1,block.data(),body1.data(),seed1.data(),detail1.data(),block_impact.data(),reuse,debug_color.data(),debug_light.data());
    std::fill(debug_color.begin(),debug_color.end(),0);std::fill(debug_light.begin(),debug_light.end(),0);
    aura002::render(q1,parry.data(),body1.data(),seed1.data(),detail1.data(),parry_impact.data(),reuse,debug_color.data(),debug_light.data());
    assert(hit!=block&&block!=parry&&hit!=parry);

    // Shrink after the first render, then grow again. Reused scratch outside
    // the active ROI must never leak into the next frame or dimensions.
    aura002::Config q2{24,32,2,18,20,9,16,23,11.,-1.,17.,.2,2.0,.12};
    std::vector<uint8_t> frame2(24*32*4*4,24),body2(18*20*4,0);
    for(int y=4;y<18;++y)for(int x=5;x<14;++x)body2[(y*18+x)*4+3]=255;
    std::vector<int32_t> seed2(24*32,0),detail2(24*32,0);
    std::vector<int32_t> impact2(24*32,0);
    seed2[16*24+12]=-1;detail2[16*24+12]=-1;
    impact2[16*24+12]=int32_t(0xffffc864u);
    compare_workspace(q2,frame2,body2,seed2,detail2,impact2,full,reuse);

    aura002::Config q3{48,36,3,24,28,30,32,34,24.,1.,19.,.1,2.3,.15};
    std::vector<uint8_t> frame3(48*36*9*4,48),body3(24*28*4,0);
    for(int y=3;y<25;++y)for(int x=4;x<21;++x)body3[(y*24+x)*4+3]=255;
    std::vector<int32_t> seed3(48*36,0),detail3(48*36,0);
    std::vector<int32_t> impact3(48*36,0);
    seed3[19*48+25]=-1;detail3[19*48+25]=-1;
    impact3[20*48+25]=int32_t(0xffce70ffu);
    compare_workspace(q3,frame3,body3,seed3,detail3,impact3,full,reuse);

    // A source-free frame must stay unchanged even after scratch held a large
    // previous distance field.
    std::fill(body3.begin(),body3.end(),0);
    std::fill(seed3.begin(),seed3.end(),0);
    std::fill(detail3.begin(),detail3.end(),0);
    std::fill(impact3.begin(),impact3.end(),0);
    auto untouched=frame3;
    std::vector<int32_t> color3(seed3.size(),0),light3(seed3.size(),0);
    aura002::render(q3,untouched.data(),body3.data(),seed3.data(),detail3.data(),impact3.data(),reuse,color3.data(),light3.data());
    assert(untouched==frame3);
    for(size_t i=0;i<color3.size();++i)assert(color3[i]==0&&light3[i]==0);

    std::cout<<"AURA_NATIVE_002 workspace/frame-only/result-color parity OK\n";
}
