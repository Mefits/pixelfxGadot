// Geometry and finish adapted from patch-gg/pixelfx rig.js (5294518), MIT.
// Copyright (c) 2026 Patch and Hugo Duprez. See LICENSE-PixelFX.txt.
#pragma once
#include "body_loft.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <vector>
#include <unordered_map>

namespace body {
using Vec = std::array<double, 3>;
using Ramp = std::array<uint32_t, 4>;
enum class Shape { Sphere, Sweep, Ellipsoid, CutTube, Triangle, Loft, SpatialLoft };
struct Primitive {
    Shape shape = Shape::Sphere;
    Vec a{}, b{}, radii{1, 1, 1};
    Vec v2{}, na{0,0,1}, nb{0,0,1}, nc{0,0,1};
    std::array<double, 9> basis{1, 0, 0, 0, 1, 0, 0, 0, 1};
    double ra = 1, rb = 1, bulge = 0;
    double depth_ratio = 1, profile = 2;
    std::vector<Section> sections;
    int part = 1, material = 0, frame = -1, group = 0, dim = 0;
    int ring_count = 4;
};
struct Config {
    int width = 64, height = 64, outline = 1;
    double ox = 0, oy = 0, density = 1;
    Vec light{0, 0, 1};
    uint32_t ink = 0xff000000, seam = 0xff303030;
    bool seams = true;
    std::vector<Ramp> materials;
    bool organic = false;
    double smooth = 0;
    std::vector<std::array<int, 2>> joins;
    double union_band = 0; // opt-in front-surface geometric smooth max, rig units
    std::vector<std::array<int, 2>> union_links;
    double normal_blend = 0; // depth band in rig units; zero retains exact legacy lighting
    std::vector<std::array<int, 2>> normal_links; // explicit primitive-index pairs
};
struct Pixel {
    float depth = 0, light = 0;
    int part = 0, material = 0, frame = -1;
    int join = -1;
    uint8_t tone = 0, dim = 0, mark = 0;
};
inline double dot(const Vec &a, const Vec &b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
inline bool bounded(double x, double limit) { return std::isfinite(x) && std::abs(x) <= limit; }
inline bool point(const Vec &p) {
    return bounded(p[0], 16384) && bounded(p[1], 16384) && bounded(p[2], 16384);
}
inline bool radius(double r) { return r >= 1e-4 && r <= 512; }

// Godot's standard build uses float32 real_t for Vector3/Basis while GDScript
// scalar math (theta/cos/sin/pow) uses double. Preserve that split: every
// vector operation rounds to float32, then widen the resulting vertices for
// the existing double-precision raster.
using FVec = std::array<float, 3>;
inline FVec narrow(const Vec &v) { return {float(v[0]), float(v[1]), float(v[2])}; }
inline Vec widen(const FVec &v) { return {double(v[0]), double(v[1]), double(v[2])}; }
inline FVec addf(const FVec &a, const FVec &b) {
    return {a[0] + b[0], a[1] + b[1], a[2] + b[2]};
}
inline FVec subf(const FVec &a, const FVec &b) {
    return {a[0] - b[0], a[1] - b[1], a[2] - b[2]};
}
inline FVec mulf(const FVec &a, float s) { return {a[0] * s, a[1] * s, a[2] * s}; }
inline float dotf(const FVec &a, const FVec &b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}
inline FVec crossf(const FVec &a, const FVec &b) {
    return {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0]};
}
inline FVec normalizedf(const FVec &v) {
    const float length_squared = dotf(v, v);
    if (length_squared == 0) return {0, 0, 0};
    const float length = std::sqrt(length_squared);
    return {v[0] / length, v[1] / length, v[2] / length};
}

// Emit the exact face order used by SpatialBody.loft(): two triangles per
// side quad, followed by low and high caps. The callback receives only faces
// surviving the original positive-screen-Z back-face/degenerate cull.
template <class F> inline size_t each_spatial_triangle(const Primitive &p, F &&visit) {
    constexpr int sides = 6;
    constexpr double tau = 6.283185307179586476925286766559;
    const int rings_count = std::min<int>(p.ring_count, int(p.sections.size()));
    std::array<int, 24> indices{};
    std::array<std::array<FVec, sides>, 24> rings{};
    std::array<std::array<FVec, sides>, 24> normals{};
    for (int i = 0; i < rings_count; ++i)
        indices[i] = int(std::lround(double(i) * double(p.sections.size() - 1) / double(rings_count - 1)));

    const FVec a = narrow(p.a), b = narrow(p.b), d = subf(b, a);
    const FVec frame_x{float(p.basis[0]), float(p.basis[3]), float(p.basis[6])};
    const FVec frame_z{float(p.basis[2]), float(p.basis[5]), float(p.basis[8])};
    const FVec axis = normalizedf(d);
    FVec front = subf(frame_z, mulf(axis, dotf(axis, frame_z)));
    if (dotf(front, front) < 0.000001f)
        front = subf(frame_x, mulf(axis, dotf(axis, frame_x)));
    front = normalizedf(front);
    const FVec right = normalizedf(crossf(front, axis));
    front = crossf(axis, right);

    for (int i = 0; i < rings_count; ++i) {
        const Section &row = p.sections[indices[i]];
        for (int j = 0; j < sides; ++j) {
            const double theta = tau * double(j) / double(sides);
            const double c = std::cos(theta), s = std::sin(theta);
            const double sx = c > 0 ? 1. : c < 0 ? -1. : 0.;
            const double sz = s > 0 ? 1. : s < 0 ? -1. : 0.;
            const double x = sx * std::pow(std::abs(c), 2. / p.profile) * (c >= 0. ? row.right : row.left);
            const double z = sz * std::pow(std::abs(s), 2. / p.profile) * row.depth;
            FVec point = addf(a, mulf(d, float(row.t)));
            point = addf(point, mulf(right, float(x)));
            point = addf(point, mulf(front, float(z)));
            rings[i][j] = point;
        }
    }
    for (int i = 0; i < rings_count; ++i) {
        for (int j = 0; j < sides; ++j) {
            const FVec tangent = subf(rings[i][(j + 1) % sides], rings[i][(j + sides - 1) % sides]);
            const FVec axial = subf(rings[std::min(i + 1, rings_count - 1)][j],
                                    rings[std::max(0, i - 1)][j]);
            normals[i][j] = normalizedf(crossf(tangent, axial));
        }
    }

    size_t emitted = 0;
    auto emit = [&](const FVec &v0, const FVec &v1, const FVec &v2,
                    const FVec &n0, const FVec &n1, const FVec &n2) {
        if (double(crossf(subf(v1, v0), subf(v2, v0))[2]) <= 0.00000001)
            return;
        visit(widen(v0), widen(v1), widen(v2), widen(n0), widen(n1), widen(n2));
        ++emitted;
    };
    for (int i = 0; i < rings_count - 1; ++i) {
        for (int j = 0; j < sides; ++j) {
            const int k = (j + 1) % sides;
            emit(rings[i][j], rings[i][k], rings[i + 1][k],
                 normals[i][j], normals[i][k], normals[i + 1][k]);
            emit(rings[i][j], rings[i + 1][k], rings[i + 1][j],
                 normals[i][j], normals[i + 1][k], normals[i + 1][j]);
        }
    }
    const FVec lo = addf(a, mulf(d, float(p.sections[indices[0]].t)));
    const FVec hi = addf(a, mulf(d, float(p.sections[indices[rings_count - 1]].t)));
    const FVec back = mulf(axis, -1.f);
    for (int j = 0; j < sides; ++j) {
        const int k = (j + 1) % sides;
        emit(lo, rings[0][k], rings[0][j], back, back, back);
        emit(hi, rings[rings_count - 1][j], rings[rings_count - 1][k], axis, axis, axis);
    }
    return emitted;
}

inline int steps(const Primitive &p) {
    return std::max(2, int(std::ceil(std::hypot(p.b[0] - p.a[0], p.b[1] - p.a[1], p.b[2] - p.a[2]) / .4)));
}
class Raster {
    std::vector<int> touched;
    std::vector<int> color_touched;
    std::vector<uint8_t> color_mark;
    std::vector<std::array<float,3>> normals;
    bool normal_active = false;
    struct Ball {
        double x, y, r;
    };
    std::vector<Ball> left_balls, right_balls;
    static double joint_radius(const Primitive &a, const Primitive &b, double smooth) {
        return 2 * std::min(a.rb, b.ra) + smooth;
    }
    static const char *validate(const Config &c, const std::vector<Primitive> &ps) {
        if (c.width < 1 || c.height < 1 || c.width > 1024 || c.height > 1024 || !bounded(c.ox, 65536) ||
            !bounded(c.oy, 65536) || !(c.density >= .125 && c.density <= 8) || !point(c.light) ||
            std::abs(dot(c.light, c.light) - 1) > 1e-5 || c.outline < 0 || c.outline > 4 ||
            c.materials.empty() || c.materials.size() > 256 || ps.size() > 512)
            return "invalid canvas, light, material table or primitive count";
        double cost = 0;
        size_t expanded_primitives = 0;
        for (const auto &p : ps) {
            if (!point(p.a) || p.part <= 0 || p.material < 0 || size_t(p.material) >= c.materials.size() ||
                p.frame < -1 || p.group < 0 || p.dim < 0 || p.dim > 3)
                return "invalid center or ownership";
            double r = p.ra;
            int stamps = 1;
            if (p.shape == Shape::SpatialLoft) {
                const double dx=p.b[0]-p.a[0],dy=p.b[1]-p.a[1],dz=p.b[2]-p.a[2];
                if (!point(p.b) || dx*dx+dy*dy+dz*dz<=0.000001 ||
                    p.sections.size()<2 || p.sections.size()>24 ||
                    p.ring_count<2 || p.ring_count>24 || !(p.profile>=2 && p.profile<=6))
                    return "invalid spatial loft frame or section count";
                for (int i=0;i<3;i++) for (int j=i;j<3;j++) {
                    double v=0;
                    for (int k=0;k<3;k++) v+=p.basis[i*3+k]*p.basis[j*3+k];
                    if (!bounded(v-(i==j),1e-5)) return "spatial loft basis must be orthonormal";
                }
                double previous=-3;
                for (const Section &v:p.sections) {
                    if (!(v.t>=-2 && v.t<=3 && v.t-previous>=1e-5) ||
                        !radius(v.left) || !radius(v.right) || !radius(v.depth) || !bounded(v.offset_z,512))
                        return "invalid spatial loft section";
                    previous=v.t;
                }
                const size_t generated=each_spatial_triangle(p,[&](const Vec &a,const Vec &b,const Vec &v2,
                    const Vec &,const Vec &,const Vec &) {
                    const double w=std::max({a[0],b[0],v2[0]})-std::min({a[0],b[0],v2[0]});
                    const double h=std::max({a[1],b[1],v2[1]})-std::min({a[1],b[1],v2[1]});
                    cost+=(std::min(double(c.width),std::ceil(w*c.density)+3)) *
                          (std::min(double(c.height),std::ceil(h*c.density)+3));
                });
                expanded_primitives+=generated;
                if (expanded_primitives>512) return "too many expanded spatial primitives";
                if (cost>16000000) return "spatial loft work budget exceeded";
                continue;
            }
            if (++expanded_primitives>512) return "too many expanded primitives";
            if (p.shape == Shape::Loft) {
                const double length=std::hypot(p.b[0]-p.a[0],p.b[1]-p.a[1]);
                if (!point(p.b)||length<.001||p.sections.size()<2||p.sections.size()>24||
                    !(p.profile>=2 && p.profile<=6))return "invalid loft frame or section count";
                double previous=-3;
                for(const Section &v:p.sections){
                    if(!(v.t>=-2 && v.t<=3 && v.t-previous>=1e-5)||
                        !radius(v.left)||!radius(v.right)||!radius(v.depth)||!bounded(v.offset_z,512))
                        return "invalid loft section";
                    previous=v.t;
                }
                for(size_t j=1;j<p.sections.size();j++){
                    const auto &a=p.sections[j-1], &b=p.sections[j];
                    double diameter=length*(b.t-a.t)+2*std::max({a.left,a.right,b.left,b.right});
                    double side=std::ceil(diameter*c.density)+3;
                    cost+=std::min(side,double(c.width))*std::min(side,double(c.height));
                }
                if(cost>16000000)return "loft work budget exceeded";
                continue;
            }
            if (p.shape == Shape::Triangle) {
                if (!point(p.b) || !point(p.v2)) return "invalid triangle positions";
                for (const auto &n : {p.na,p.nb,p.nc})
                    if (!point(n) || std::abs(dot(n,n)-1)>1e-5) return "invalid triangle normal";
                const double w = std::max({p.a[0],p.b[0],p.v2[0]})-std::min({p.a[0],p.b[0],p.v2[0]});
                const double h = std::max({p.a[1],p.b[1],p.v2[1]})-std::min({p.a[1],p.b[1],p.v2[1]});
                cost += (std::min(double(c.width),std::ceil(w*c.density)+3)) *
                        (std::min(double(c.height),std::ceil(h*c.density)+3));
                if (cost>16000000) return "triangle work budget exceeded";
                continue;
            }
            if (p.shape == Shape::Ellipsoid) {
                for (auto axis : p.radii)
                    if (!radius(axis))
                        return "invalid axes";
                for (int i = 0; i < 3; i++)
                    for (int j = i; j < 3; j++) {
                        double v = 0;
                        for (int k = 0; k < 3; k++)
                            v += p.basis[i * 3 + k] * p.basis[j * 3 + k];
                        if (!bounded(v - (i == j), 1e-5))
                            return "basis must be orthonormal";
                    }
                r = *std::max_element(p.radii.begin(), p.radii.end());
            } else {
                if (!radius(r))
                    return "invalid radius";
                if (p.shape == Shape::Sweep) {
                    if (!point(p.b) || !radius(p.rb) || !bounded(p.bulge, 512) ||
                        std::min(r, p.rb) + std::min(0., p.bulge) < 1e-4)
                        return "invalid sweep";
                    r = std::max(r, p.rb) + std::max(0., p.bulge);
                    stamps = steps(p) + 1;
                } else if (p.shape == Shape::CutTube) {
                    const double len = std::hypot(p.b[0]-p.a[0],p.b[1]-p.a[1]);
                    if (!point(p.b) || !radius(p.rb) || p.a[2] != p.b[2] ||
                        !(len >= .0001) || !(p.depth_ratio >= .1 && p.depth_ratio <= 2) ||
                        !(p.profile >= 2 && p.profile <= 6))
                        return "invalid coplanar cut tube";
                    r = len * .5 + std::max(p.ra,p.rb);
                } else if (p.shape != Shape::Sphere)
                    return "unknown shape";
            }
            const double side = std::ceil(2 * r * c.density) + 3;
            cost += stamps * (1 + std::min(side, double(c.width)) * std::min(side, double(c.height)));
            if (cost > 16000000)
                return "geometry work budget exceeded";
        }
        if (!(c.smooth >= 0 && c.smooth <= 8) || c.joins.size() > 64 ||
            (!c.organic && (c.smooth != 0 || !c.joins.empty())))
            return "invalid smoothing configuration";
        for (auto pair : c.joins) {
            if (pair[0] < 0 || pair[1] < 0 || size_t(pair[0]) >= ps.size() || size_t(pair[1]) >= ps.size() ||
                pair[0] == pair[1])
                return "invalid join indices";
            const auto &a = ps[pair[0]], &b = ps[pair[1]];
            if (a.shape != Shape::Sweep || b.shape != Shape::Sweep || a.b != b.a || a.a[2] != a.b[2] ||
                b.a[2] != b.b[2] || a.group == 0 || a.group != b.group || a.material != b.material)
                return "join requires adjacent coplanar sweeps with common group and material";
            double side = std::ceil(2 * joint_radius(a, b, c.smooth) * c.density) + 3;
            cost += (1 + std::min(side, double(c.width)) * std::min(side, double(c.height))) *
                    (steps(a) + steps(b) + 2);
            if (cost > 16000000)
                return "joint work budget exceeded";
        }
        if (!(c.normal_blend>=0 && c.normal_blend<=3) || c.normal_links.size()>64 ||
            (c.normal_blend==0 && !c.normal_links.empty()))
            return "invalid normal blend";
        if (c.normal_blend>0) {
            for (auto pair:c.normal_links) {
                if(pair[0]<0 || pair[1]<0 || pair[0]==pair[1] ||
                   size_t(pair[0])>=ps.size() || size_t(pair[1])>=ps.size())
                    return "invalid normal link indices";
                const auto &a=ps[pair[0]], &b=ps[pair[1]];
                if(a.shape!=Shape::Loft || b.shape!=Shape::Loft || a.material!=b.material)
                    return "normal links require same-material lofts";
                for(size_t j=0;j<ps.size();++j)
                    if((j!=size_t(pair[0]) && ps[j].part==a.part) ||
                       (j!=size_t(pair[1]) && ps[j].part==b.part))
                        return "normal link owners must be unique";
            }
            for(size_t i=0;i<c.normal_links.size();++i)
                for(size_t j=0;j<i;++j)
                    if(c.normal_links[i]==c.normal_links[j] ||
                       (c.normal_links[i][0]==c.normal_links[j][1] && c.normal_links[i][1]==c.normal_links[j][0]))
                        return "duplicate normal link";
            cost += double(c.width)*c.height*c.normal_links.size()*2;
            if(cost>16000000)return "normal blend work budget exceeded";
        }
        if (c.union_band>0 && c.normal_blend>0) return "front union and normal blend are mutually exclusive";
        if (!(c.union_band>=0 && c.union_band<=3) || c.union_links.size()>64 ||
            (c.union_band==0 && !c.union_links.empty()))
            return "invalid front union";
        if (c.union_band>0) {
            for (auto pair:c.union_links) {
                if(pair[0]<0 || pair[1]<0 || pair[0]==pair[1] ||
                   size_t(pair[0])>=ps.size() || size_t(pair[1])>=ps.size())
                    return "invalid union link indices";
                const auto &a=ps[pair[0]], &b=ps[pair[1]];
                if(a.shape!=Shape::Loft || b.shape!=Shape::Loft || a.material!=b.material)
                    return "union links require same-material lofts";
                for(size_t j=0;j<ps.size();++j)
                    if((j!=size_t(pair[0]) && ps[j].part==a.part) ||
                       (j!=size_t(pair[1]) && ps[j].part==b.part))
                        return "union link owners must be unique";
            }
            for(size_t i=0;i<c.union_links.size();++i)
                for(size_t j=0;j<i;++j)
                    if(c.union_links[i]==c.union_links[j] ||
                       (c.union_links[i][0]==c.union_links[j][1] && c.union_links[i][1]==c.union_links[j][0]))
                        return "duplicate union link";
            cost += double(c.width)*c.height*c.union_links.size()*10;
            if(cost>16000000)return "front union work budget exceeded";
        }
        return nullptr;
    }
    template <class F> void stamp(const Config &c, const Vec &a, double r, F sample) {
        const int left = std::max(0, int(std::floor(c.ox + (a[0] - r) * c.density)));
        const int right = std::min(c.width - 1, int(std::ceil(c.ox + (a[0] + r) * c.density)));
        const int top = std::max(0, int(std::floor(c.oy + (a[1] - r) * c.density)));
        const int bottom = std::min(c.height - 1, int(std::ceil(c.oy + (a[1] + r) * c.density)));
        // rig.js visits increasing world Y (decreasing screen Y). Cleanup is ordered.
        for (int y = bottom; y >= top; y--)
            for (int x = left; x <= right; x++) {
                ++samples;
                sample(y * c.width + x, (x - c.ox) / c.density - a[0], (y - c.oy) / c.density - a[1]);
            }
    }
    void plot(int i, double z, double light, const Primitive &p, const Vec *normal=nullptr) {
        Pixel &v = pixels[i];
        if (v.part && z <= v.depth)
            return;
        if (!v.part)
            touched.push_back(i);
        if(normal_active) normals[i]=normal?std::array<float,3>{float((*normal)[0]),float((*normal)[1]),float((*normal)[2])}:std::array<float,3>{0,0,0};
        v.depth = float(z);
        v.light = float(light);
        v.part = p.part;
        v.material = p.material;
        v.join = -1;
        v.frame = p.frame;
        v.dim = uint8_t(p.dim);
    }
    void sphere(const Config &c, const Primitive &p, const Vec &a, double r) {
        stamp(c, a, r, [&](int i, double x, double y) {
            double xy = x * x + y * y;
            if (xy > r * r)
                return;
            double z = std::sqrt(r * r - xy);
            plot(i, a[2] + z, dot({x / r, y / r, z / r}, c.light), p);
        });
    }
    void ellipsoid(const Config &c, const Primitive &p) {
        double m[9]{};
        for (int i = 0; i < 3; i++)
            for (int j = 0; j < 3; j++)
                for (int k = 0; k < 3; k++)
                    m[i * 3 + j] += p.basis[i * 3 + k] * (1 / (p.radii[k] * p.radii[k])) * p.basis[j * 3 + k];
        stamp(c, p.a, *std::max_element(p.radii.begin(), p.radii.end()), [&](int i, double x, double y) {
            double b = 2 * (m[2] * x + m[5] * y), d = m[0] * x * x + 2 * m[1] * x * y + m[4] * y * y - 1;
            double disc = b * b - 4 * m[8] * d;
            if (disc < 0)
                return;
            double z = (-b + std::sqrt(disc)) / (2 * m[8]);
            Vec n{m[0] * x + m[1] * y + m[2] * z, m[3] * x + m[4] * y + m[5] * z,
                  m[6] * x + m[7] * y + m[8] * z};
            plot(i, p.a[2] + z, dot(n, c.light) / std::sqrt(dot(n, n)), p);
        });
    }
    // New Sol shape (not an upstream PixelFX primitive). A tapered, flat-ended
    // XY tube with superelliptic cross-section and analytic visible surface.
    void cut_tube(const Config &c, const Primitive &p) {
        const double dx = p.b[0]-p.a[0], dy = p.b[1]-p.a[1];
        const double len = std::hypot(dx,dy), ux = dx/len, uy = dy/len;
        const double vx = -uy, vy = ux, dr = (p.rb-p.ra)/len;
        const Vec center{(p.a[0]+p.b[0])*.5,(p.a[1]+p.b[1])*.5,p.a[2]};
        stamp(c,center,len*.5+std::max(p.ra,p.rb),[&](int i,double x,double y) {
            const double s = x*ux+y*uy+len*.5;
            if (s < 0 || s > len) return;
            const double r = p.ra+dr*s, w = (x*vx+y*vy)/r;
            if (std::abs(w)>1) return;
            const double t = std::pow(std::max(0.,1-std::pow(std::abs(w),p.profile)),1/p.profile);
            const double side = std::copysign(std::pow(std::abs(w),p.profile-1),w);
            const Vec n{vx*side-ux*dr,vy*side-uy*dr,std::pow(t,p.profile-1)/p.depth_ratio};
            const double norm = std::sqrt(dot(n,n));
            plot(i,p.a[2]+r*p.depth_ratio*t,norm?dot(n,c.light)/norm:0,p);
        });
    }
    void loft(const Config &c,const Primitive &p) {
        const double dx=p.b[0]-p.a[0],dy=p.b[1]-p.a[1],len=std::hypot(dx,dy);
        const double ux=dx/len,uy=dy/len;
        for(size_t j=1;j<p.sections.size();j++){
            const Section &a=p.sections[j-1], &b=p.sections[j];
            const double mid=(a.t+b.t)*.5;
            const Vec center{p.a[0]+dx*mid,p.a[1]+dy*mid,0};
            const double radius=(b.t-a.t)*len*.5+std::max({a.left,a.right,b.left,b.right});
            const LoftSpan span{len,ux,uy,p.a[2],p.b[2],p.profile,a,b};
            stamp(c,center,radius,[&](int i,double x,double y){
                LoftHit h;
                if(span.sample(mid*len+x*ux+y*uy,-x*uy+y*ux,h))
                    plot(i,h.front,dot(h.normal,c.light),p,&h.normal);
            });
        }
    }
    // Optional 2.5D triangle surface. Integer sample centers, inclusive shared
    // edges, deterministic existing depth rule; degenerate projections emit nothing.
    void triangle(const Config &c, const Primitive &p, const Vec &a, const Vec &b, const Vec &v2,
                  const Vec &na, const Vec &nb, const Vec &nc) {
        const double ux=b[0]-a[0], uy=b[1]-a[1];
        const double vx=v2[0]-a[0], vy=v2[1]-a[1], det=ux*vy-uy*vx;
        if (std::abs(det)<1e-10) return;
        const int left=std::max(0,int(std::floor(c.ox+c.density*std::min({a[0],b[0],v2[0]}))));
        const int right=std::min(c.width-1,int(std::ceil(c.ox+c.density*std::max({a[0],b[0],v2[0]}))));
        const int top=std::max(0,int(std::floor(c.oy+c.density*std::min({a[1],b[1],v2[1]}))));
        const int bottom=std::min(c.height-1,int(std::ceil(c.oy+c.density*std::max({a[1],b[1],v2[1]}))));
        for (int y=bottom;y>=top;--y) for(int x=left;x<=right;++x) {
            ++samples;
            const double px=(x-c.ox)/c.density-a[0], py=(y-c.oy)/c.density-a[1];
            const double beta=(px*vy-py*vx)/det, gamma=(ux*py-uy*px)/det, alpha=1-beta-gamma;
            if (alpha < -1e-9 || beta < -1e-9 || gamma < -1e-9) continue;
            const Vec n{alpha*na[0]+beta*nb[0]+gamma*nc[0],alpha*na[1]+beta*nb[1]+gamma*nc[1],
                        alpha*na[2]+beta*nb[2]+gamma*nc[2]};
            const double norm=std::sqrt(dot(n,n));
            plot(y*c.width+x,alpha*a[2]+beta*b[2]+gamma*v2[2],norm>1e-10?dot(n,c.light)/norm:0,p);
        }
    }
    void triangle(const Config &c, const Primitive &p) {
        triangle(c,p,p.a,p.b,p.v2,p.na,p.nb,p.nc);
    }
    void spatial_loft(const Config &c, const Primitive &p) {
        spatial_triangles+=each_spatial_triangle(p,[&](const Vec &a,const Vec &b,const Vec &v2,
            const Vec &na,const Vec &nb,const Vec &nc) {
            triangle(c,p,a,b,v2,na,nb,nc);
        });
    }
    // At constant center Z, a sampled sweep has exact squared front height
    // max(r*r - dx*dx - dy*dy). Negative values extend the field outside it.
    template <class F> static void each_ball(const Primitive &p, int n, F visit) {
        for (int k = 0; k <= n; k++) {
            double u = double(k) / n;
            Vec center{};
            for (int j = 0; j < 3; j++)
                center[j] = p.a[j] + (p.b[j] - p.a[j]) * u;
            visit(center, p.ra + (p.rb - p.ra) * u + p.bulge * std::sin(u * 3.14159265358979323846));
        }
    }
    void balls(const Primitive &p, std::vector<Ball> &out) {
        int n = steps(p);
        out.clear();
        buffer_growths += out.capacity() < size_t(n + 1);
        out.reserve(n + 1);
        each_ball(p, n, [&](const Vec &c, double r) { out.push_back({c[0], c[1], r}); });
    }
    struct Field {
        double h, dx, dy;
    };
    static Field surface(const std::vector<Ball> &balls, double x, double y) {
        Field best{-1e30, 0, 0};
        for (const auto &b : balls) {
            double dx = x - b.x, dy = y - b.y, h = b.r * b.r - dx * dx - dy * dy;
            if (h > best.h)
                best = {h, -2 * dx, -2 * dy};
        }
        return best;
    }
    void smooth_joint(const Config &c, const Primitive &a, const Primitive &b, int join) {
        balls(a, left_balls);
        balls(b, right_balls);
        const double radius = joint_radius(a, b, c.smooth), rr = radius * radius;
        const double band = 2 * std::min(a.rb, b.ra) * c.smooth;
        stamp(c, a.b, radius, [&](int i, double dx, double dy) {
            const double falloff = 1 - (dx * dx + dy * dy) / rr;
            if (falloff <= 0)
                return;
            const double w = band * falloff * falloff;
            field_tests += left_balls.size() + right_balls.size();
            auto u = surface(left_balls, dx + a.b[0], dy + a.b[1]);
            auto v = surface(right_balls, dx + a.b[0], dy + a.b[1]);
            if (std::abs(u.h - v.h) >= w)
                return;
            // Polynomial smooth maximum; differentiate the varying band for lighting.
            double t = .5 + .5 * (u.h - v.h) / w, mix = t * (1 - t);
            double h = t * u.h + (1 - t) * v.h + w * mix;
            if (h < 0)
                return;
            double dz = std::sqrt(h), z = a.b[2] + dz;
            if (pixels[i].part && z <= pixels[i].depth)
                return;
            double dw = -4 * band * falloff / rr;
            Vec normal{-(t * u.dx + (1 - t) * v.dx + mix * dw * dx),
                       -(t * u.dy + (1 - t) * v.dy + mix * dw * dy), 2 * dz};
            double length = std::sqrt(dot(normal, normal));
            plot(i, z, length ? dot(normal, c.light) / length : 0, u.h >= v.h ? a : b);
            pixels[i].join = join;
        });
    }
    // Sample the adjacent loft at the SAME camera ray. Only its normal is
    // mixed; the visible front depth/ownership and silhouette never change.
    static bool sample_loft(const Primitive &p,double x,double y,LoftHit &h) {
        const double dx=p.b[0]-p.a[0],dy=p.b[1]-p.a[1],len=std::hypot(dx,dy);
        const double ux=dx/len,uy=dy/len;
        x-=p.a[0];y-=p.a[1];
        const double s=x*ux+y*uy,v=-x*uy+y*ux,t=s/len;
        if(t<p.sections.front().t || t>p.sections.back().t)return false;
        auto it=std::lower_bound(p.sections.begin()+1,p.sections.end(),t,
            [](const Section &a,double x){return a.t<x;});
        if(it==p.sections.end())return false;
        const LoftSpan span{len,ux,uy,p.a[2],p.b[2],p.profile,*(it-1),*it};
        if(!span.sample(s,v,h))return false;
        h.clearance=std::min({(t-p.sections.front().t)*len,(p.sections.back().t-t)*len,(h.front-h.back)*.5});
        return true;
    }
    // Same-ray bounded geometric correction, NOT a full 3D SDF union.
    // Fade at axial/lateral boundaries and at vanishing interval overlap.
    static double ease(double x) {
        x=std::clamp(x,0.,1.); return x*x*(3-2*x);
    }
    static bool union_front(const Primitive &a,const Primitive &b,double x,double y,double band,double &front,double &gain) {
        LoftHit u{},v{};
        if(!sample_loft(a,x,y,u)||!sample_loft(b,x,y,v))return false;
        front=std::max(u.front,v.front);
        const double overlap=std::min(u.front,v.front)-std::max(u.back,v.back);
        const double k=band*ease(overlap/.65)*ease(std::min(u.clearance,v.clearance)/.55);
        const double d=std::abs(u.front-v.front);
        gain=0;
        if(k>1e-9 && d<k) {
            const double h=k-d;
            gain=h*h/(4*k);
            front+=gain;
        }
        return true;
    }
    void unite_fronts(const Config &c,const std::vector<Primitive> &ps) {
        std::unordered_map<int,std::vector<std::array<int,2>>> links;
        for(auto pair:c.union_links){
            links[ps[pair[0]].part].push_back(pair);
            links[ps[pair[1]].part].push_back(pair);
        }
        for(int i:touched){
            auto &p=pixels[i];
            auto it=links.find(p.part);
            if(it==links.end())continue;
            const double x=(i%c.width-c.ox)/c.density,y=(i/c.width-c.oy)/c.density;
            double best=0,best_light=p.light;
            const double original=p.depth;
            for(auto pair:it->second){
                const auto &a=ps[pair[0]],&b=ps[pair[1]];
                double z,g;
                ++union_tests;
                if(!union_front(a,b,x,y,c.union_band,z,g)||g<=1e-6)continue;
                // Only the original visible pair may be corrected; do not
                // promote a buried link through an unrelated occluding part.
                if(std::abs((z-g)-original)>2e-4 || g<=best)continue;
                constexpr double e=.005;
                double xp,xm,yp,ym,unused;
                union_tests+=4;
                if(!union_front(a,b,x+e,y,c.union_band,xp,unused)||
                   !union_front(a,b,x-e,y,c.union_band,xm,unused)||
                   !union_front(a,b,x,y+e,c.union_band,yp,unused)||
                   !union_front(a,b,x,y-e,c.union_band,ym,unused))continue;
                const Vec n{-(xp-xm)/(2*e),-(yp-ym)/(2*e),1};
                best=g;best_light=dot(n,c.light)/std::sqrt(dot(n,n));
            }
            if(best>0){
                p.depth=float(original+best);p.light=float(best_light);
                ++union_pixels;
            }
        }
    }
    void blend_normals(const Config &c,const std::vector<Primitive> &ps) {
        std::unordered_map<int,std::vector<const Primitive*>> links;
        for(auto pair:c.normal_links){
            const auto &a=ps[pair[0]],&b=ps[pair[1]];
            links[a.part].push_back(&b); links[b.part].push_back(&a);
        }
        for(int i:touched){
            auto &p=pixels[i];
            auto it=links.find(p.part);
            if(it==links.end())continue;
            const auto &src=normals[i];
            Vec n{src[0],src[1],src[2]};
            if(dot(n,n)<.5)continue;
            const double x=(i%c.width-c.ox)/c.density,y=(i/c.width-c.oy)/c.density;
            bool mixed=false;
            for(const Primitive *other:it->second){
                LoftHit h;
                ++normal_tests;
                if(!sample_loft(*other,x,y,h))continue;
                const double delta=std::abs(double(p.depth)-h.front);
                if(delta>=c.normal_blend)continue;
                double w=1-delta/c.normal_blend;
                w=w*w*(3-2*w);
                // Prevent near-opposing normals from cancelling. This is a
                // lighting correction, not a smooth geometric union.
                if(dot(Vec{src[0],src[1],src[2]},h.normal)<-.25)continue;
                for(int k=0;k<3;++k)n[k]+=w*h.normal[k];
                mixed=true;
            }
            if(mixed){
                const double len=std::sqrt(dot(n,n));
                if(len>1e-8){p.light=float(dot(n,c.light)/len);++normal_pixels;}
            }
        }
    }
    inline void write_color(int index,uint32_t value) {
        if(!color_mark[index]){
            color_mark[index]=1;
            color_touched.push_back(index);
        }
        color[index]=value;
    }
    void finish(const Config &c) {
        for (int i : touched) {
            auto &p = pixels[i];
            int t = p.light > .8 ? 0 : p.light > .42 ? 1 : p.light > .08 ? 2 : 3;
            p.tone = uint8_t(std::min(3, t + p.dim));
        }
        for (int i : touched) {
            auto &p = pixels[i];
            int x = i % c.width, y = i / c.width, votes[4]{};
            auto visit = [&](int j) {
                if (pixels[j].part == p.part)
                    ++votes[pixels[j].tone];
            };
            if (x > 0)
                visit(i - 1);
            if (x + 1 < c.width)
                visit(i + 1);
            if (y > 0)
                visit(i - c.width);
            if (y + 1 < c.height)
                visit(i + c.width);
            auto best = std::max_element(votes, votes + 4);
            if (!votes[p.tone] && *best)
                p.tone = uint8_t(best - votes);
            auto seam = [&](int j) {
                auto &q = pixels[j];
                if (!q.part || q.part == p.part)
                    return;
                if (p.join >= 0 && p.join == q.join && std::abs(p.depth - q.depth) <= 2.2)
                    return;
                auto &far = p.depth < q.depth ? p : q;
                far.mark = std::max<uint8_t>(far.mark, std::abs(p.depth - q.depth) > 2.2 ? 2 : 1);
            };
            if (c.seams && x + 1 < c.width)
                seam(i + 1);
            if (c.seams && y + 1 < c.height)
                seam(i + c.width);
            for (int dy = -c.outline; dy <= c.outline; dy++) {
                int row = y + dy, span = c.outline - std::abs(dy);
                if (row < 0 || row >= c.height)
                    continue;
                for (int col = std::max(0, x - span); col <= std::min(c.width - 1, x + span); col++) {
                    int j = row * c.width + col;
                    if (!pixels[j].part)
                        write_color(j,c.ink);
                }
            }
        }
        for (int i : touched) {
            auto &p = pixels[i];
            write_color(i,p.mark == 2 ? c.ink : p.mark == 1 ? c.seam : c.materials[p.material][p.tone]);
        }
    }

  public:
    std::vector<Pixel> pixels;
    std::vector<uint32_t> color; // 0xAABBGGRR
    uint64_t samples = 0, spatial_triangles = 0, field_tests = 0, normal_tests=0, normal_pixels=0, union_tests=0, union_pixels=0;
    int buffer_growths = 0;
    bool full_clear = false; // Test oracle for the original full-buffer initialization path.
    size_t body_pixels() const { return touched.size(); }
    const char *render(const Config &c, const std::vector<Primitive> &ps) {
        if (const char *error = validate(c, ps))
            return error;
        size_t area = size_t(c.width) * c.height;
        field_tests = normal_tests = normal_pixels = union_tests = union_pixels = 0;
        normal_active=c.normal_blend>0 && !c.normal_links.empty();
        buffer_growths = int(pixels.capacity() < area) + int(color.capacity() < area) +
                         int(touched.capacity() < area) + int(color_mark.capacity() < area) +
                         int(color_touched.capacity() < area);
        if(normal_active)buffer_growths+=int(normals.capacity()<area);
        if(full_clear){
            pixels.assign(area,Pixel{});
            color.assign(area,0);
            color_mark.assign(area,0);
            if(normal_active)normals.assign(area,{0,0,0});
        }else{
            // Every rasterized body pixel is in touched; every body/outline
            // output pixel is in color_touched. Clear only those prior writes.
            for(int i:touched){
                if(i>=0&&size_t(i)<pixels.size())pixels[i]=Pixel{};
                if(i>=0&&size_t(i)<normals.size())normals[i]={0,0,0};
            }
            for(int i:color_touched){
                if(i>=0&&size_t(i)<color.size())color[i]=0;
                if(i>=0&&size_t(i)<color_mark.size())color_mark[i]=0;
            }
            pixels.resize(area);
            color.resize(area,0);
            color_mark.resize(area,0);
            if(normal_active)normals.resize(area,{0,0,0});
        }
        touched.clear();
        color_touched.clear();
        touched.reserve(area);
        color_touched.reserve(area);
        samples = spatial_triangles = 0;
        for (const auto &p : ps) {
            if (p.shape == Shape::Ellipsoid)
                ellipsoid(c, p);
            else if (p.shape == Shape::Sphere)
                sphere(c, p, p.a, p.ra);
            else if (p.shape == Shape::Loft)
                loft(c,p);
            else if (p.shape == Shape::SpatialLoft)
                spatial_loft(c,p);
            else if (p.shape == Shape::CutTube)
                cut_tube(c,p);
            else if (p.shape == Shape::Triangle)
                triangle(c,p);
            else
                each_ball(p, steps(p), [&](const Vec &center, double r) { sphere(c, p, center, r); });
        }
        if (c.organic && c.smooth > 0) {
            for (size_t i = 0; i < c.joins.size(); i++) {
                auto pair = c.joins[i];
                smooth_joint(c, ps[pair[0]], ps[pair[1]], int(i));
            }
        }
        if(c.union_band>0)unite_fronts(c,ps);
        if(normal_active)blend_normals(c,ps);
        finish(c);
        return nullptr;
    }
};
} // namespace body
