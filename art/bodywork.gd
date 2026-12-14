extends RefCounted
## Surface response to the resident solver's local panel and mount data.
## All printed markings use undeformed positions so they stay on the skin.

# Shared by the solid jet and its light. The outlet follows bumper crush.
const JET:="""
uniform vec2 drift;
uniform bool truck;

vec3 exhaust_mount(float side,float damage_level) {
    vec3 p=vec3(-2.248,truck?.457:.261,side*(truck?.666:.642));
    float d=damage_level*smoothstep(.05,.72,abs(p.z));
    return p+vec3(.216,.029+.051*sin(18.*p.z),.057*side)*d;
}
vec3 jet_colour() {
    if (drift.x>=3.) return vec3(1.,.226,.023);
    if (drift.x>=2.) return vec3(.48,1.,.058);
    if (drift.x>=1.) return vec3(.035,.82,1.);
    return vec3(.045,.32,1.);
}
float jet_length(float phase) {
    float wave=.096*sin(phase)+.055*cos(phase*2.33);
    float tier=floor(drift.x);
    float ready=(.16+.11*tier+.035*drift.x)*(1.+wave);
    float burst=(1.16+.32*tier)*(1.+wave*.68);
    return mix(ready,burst,smoothstep(0.,.135,drift.y));
}
"""

const FINISH:="""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
"""+JET+"""
uniform vec2 roll;
uniform float steering;
uniform float dent;
uniform bool braking;
uniform bool boost;
uniform bool offroad;
uniform bool structural;
uniform bool released;
uniform vec3 socket;
uniform vec4 springs;
uniform vec3 columns[7];
uniform vec4 damage[8];
varying vec3 original;
varying float wear;
varying flat float pane;

vec2 turn(vec2 p,float a) {
    float c=cos(a),s=sin(a);
    return vec2(c*p.x-s*p.y,s*p.x+c*p.y);
}

float noise21(vec2 p) {
    vec3 q=fract(p.xyx*vec3(.1091,.0973,.1069));
    q+=dot(q,q.yzx+vec3(19.19));
    return fract((q.x+q.y)*q.z);
}

float shortening(vec3 p) {
    if (!structural) return dent;
    vec2 origin=truck?vec2(-.99,.52):vec2(-.9,.28);
    vec2 step_size=truck?vec2(.33,.30):vec2(.30,.25);
    vec2 uv=clamp((p.zy-origin)/step_size,vec2(0.),vec2(6.,2.));
    int i=min(5,int(uv.x));
    vec3 rows=mix(columns[i],columns[i+1],uv.x-float(i));
    return mix(mix(rows.x,rows.y,min(1.,uv.y)),rows.z,max(0.,uv.y-1.));
}

// Front and rear panels are separate meshes. At release the same field
// is sampled at the attachment centre, preserving its free-body origin.
vec3 shape(vec3 p,int id) {
    float side=p.z<0.?-1.:1.;
    float d=damage[max(id,0)].x;
    if (p.x>.97) {
        float local=shortening(p);
        float amount=smoothstep(1.01,2.14,p.x);
        float lid=(1.-smoothstep(.58,.87,abs(p.z)))*smoothstep(.49,.73,p.y-(truck?.41:0.));
        float ridge=.37+.075*sin(5.*p.z);
        float fold=max(0.,min(amount/ridge,(.71-amount)/(.71-ridge)));
        float lip=max(0.,1.-abs(amount-.82)*5.55);
        float lift=.64*sqrt(max(0.,local*(1.8-local)))*smoothstep(0.,.049,local);
        p.x-=local*mix(smoothstep(1.61,2.18,p.x),amount,lid);
        p.y+=lid*lift*(.76*fold+.38*lip);
        p.z+=local*p.z*.28*(1.-lid)*sin(amount*3.14159);
        if (!released && (id==0 || id==1)) {
            float loose=smoothstep(.32,.98,d);
            p.y-=loose*(.045+.12*abs(p.z));
            p.z+=side*loose*.095;
        }
        if (!released && id==2) p.y+=.15*amount*smoothstep(.45,1.,d);
    } else if (id==3 || id==4) {
        float crease=sin(p.x*9.+p.y*6.);
        float bulge=max(0.,1.-abs(p.x))*max(0.,1.-abs(p.y-(truck?.84:.52))*2.8);
        p.z-=side*d*bulge*(.155+.048*crease);
        if (!released) {
            vec2 pin=truck?vec2(.64,.94*side):vec2(.84,.855*side);
            p.xz=pin+turn(p.xz-pin,-side*.27*smoothstep(.48,.99,d));
            p.y-=smoothstep(.56,1.,d)*(.84-p.x)*.058;
        }
    } else if (id==7 && truck) {
        if (!released) p.y+=.09*d*(p.x+1.85);
    } else if (id==7) {
        float bend=d*(.52*abs(p.z)+.48*p.z*(damage[6].x>=damage[5].x?1.:-1.));
        p.y-=bend*.19;
        p.x+=bend*.124;
        p.y+=.08*d*(p.x+1.95);
    } else if (p.x< -1.4) {
        float corner=p.z<0.?damage[5].x:damage[6].x;
        float depth=corner*smoothstep(1.43,2.18,-p.x);
        float crush=depth*smoothstep(.05,.72,abs(p.z));
        p.x+=.216*crush;
        p.y+=crush*(.029+.051*sin(18.*p.z));
        p.z+=crush*.057*side;
        if (!released && (id==5 || id==6)) {
            float loose=smoothstep(.29,.99,d);
            p.y-=loose*abs(p.z)*.24;
            p.z+=side*loose*.093;
        }
    }
    return p;
}

void vertex() {
    original=VERTEX;
    int id=int(UV.y+.5)-2;
    wear=0.;
    pane=0.;
    if (id==-1) {
        int i=(VERTEX.x>0.?0:2)+(VERTEX.z>0.?1:0);
        vec3 centre=vec3(sign(VERTEX.x)*1.32,truck?.525:.355,sign(VERTEX.z)*(truck?.94:.82));
        vec3 p=VERTEX-centre;
        if (offroad && !truck) {
            centre.y=.29;
            p.xy*=.405/.355;
            p.z*=1.065;
        } else if (UV.x==10. && !truck) {
            p=vec3(0.);
        }
        centre.y+=springs[i];
        float wheel_angle=(i<2)?roll.x:roll.y;
        p.xy=turn(p.xy,-wheel_angle);
        NORMAL.xy=turn(NORMAL.xy,-wheel_angle);
        if (i<2) {
            p.xz=turn(p.xz,-steering);
            NORMAL.xz=turn(NORMAL.xz,-steering);
        }
        VERTEX=centre+p;
    } else if (UV.x==7.) {
        if (drift.x>0. || drift.y>0.) {
            float side=sign(VERTEX.z);
            float t=TIME*46.+side*2.3;
            float u=clamp((-VERTEX.x-2.248)/.71,0.,1.);
            vec3 local=VERTEX-exhaust_mount(side,0.);
            local.x=-jet_length(t)*u;
            local.yz*=1.+smoothstep(0.,.34,u)*(.09*drift.x+.36*smoothstep(0.,.135,drift.y));
            local.y+=u*.027*sin(t*1.31);
            VERTEX=exhaust_mount(side,damage[side<0.?5:6].x)+local;
        } else if (!boost) {
            VERTEX=vec3(-2.16,.3,0.);
        } else {
            float u=clamp((-VERTEX.x-2.24)/.70,0.,1.);
            float t=TIME*46.+sign(VERTEX.z)*2.3;
            VERTEX.x+=u*(.11*sin(t)+.055*cos(t*2.33));
            VERTEX.y+=u*.03*sin(t*1.31);
        }
    } else {
        if (id>=0) {
            vec4 m=damage[id];
            wear=clamp(.82*m.x+.12*m.y+.06*m.z,0.,1.);
        }
        if (VERTEX.x>.97) wear=max(wear,smoothstep(.0,.32,shortening(VERTEX))*smoothstep(1.,1.69,VERTEX.x));
        if (VERTEX.x< -1.4 && id<0) wear=max(wear,damage[VERTEX.z<0.?5:6].x*.68);
        if (UV.x==4.) {
            pane=(id==3 || id==4)?2.:(VERTEX.x>0.?1.:-1.);
            if (pane==1.) wear=max(damage[2].x,dent*2.9);
            if (pane==-1.) wear=max(max(damage[5].x,damage[6].x),max(damage[7].x,dent*1.42));
        }
        VERTEX=shape(VERTEX,id);
        if (released) VERTEX+=socket-shape(socket,id);
    }
}

// Kinked radial cracks with discontinuous transverse branches.
// Filtering in projected pixels prevents fine lines from flickering.
float fracture(vec2 p,float level,float seed,float aa) {
    float reach=.63*smoothstep(.04,.94,level);
    float r=length(p);
    if (r>=reach) return 0.;
    float angle=atan(p.y,p.x+.00001)*1.90986+seed;
    float branch=floor(angle+.5);
    float random=noise21(vec2(branch,seed));
    float kink=max(0.,r-.16*(.2+random));
    float delta=(angle-branch)*r*.524+(random-.5)*(kink-.8*max(0.,r-.2));
    float spur=abs(delta-.46*(r-.07-random*.18));
    float arc=abs(r-.079-.17*random+.35*delta);
    float gap=min(abs(delta),min(arc,spur+.0016));
    float ink=1.-smoothstep(.0016,.003+aa,gap);
    return ink*(1.-smoothstep(reach*(.32+.45*random),reach,r));
}

void fragment() {
    int mat=int(UV.x+.5);
    vec3 base=COLOR.rgb;
    vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
    float edge=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),3.);
    float sky=smoothstep(-.05,.34,ray.y);
    vec3 seam=cross(dFdx(VERTEX),dFdy(VERTEX));
    float px=clamp(length(fwidth(original))*.42,.001,.019);
    if (wear>.001 && dot(seam,seam)>1e-10) NORMAL=normalize(seam)*(dot(seam,NORMAL)<0.?-1.:1.);
    ROUGHNESS=.66;
    if (mat==1 || mat==2) {
        ROUGHNESS=mat==1?.235:.33;
        METALLIC=mat==1?.36:.08;
        CLEARCOAT=.86;
        CLEARCOAT_ROUGHNESS=.21;
        base*=.80+.21*sky+.20*smoothstep(.3,1.,original.y);
        base+=vec3(.14,.17,.21)*edge*(.45+sky);
        if (mat==1) EMISSION=.075*base;
        if (wear>.006) {
            vec2 uv=vec2(original.x+original.z-.27*original.y,original.y+.13*original.z);
            float scuff=noise21(floor(uv*vec2(6.,91.)));
            float grain=noise21(floor(uv*33.));
            float chip=smoothstep(.69,.97,scuff+.12*grain)*smoothstep(.17,.81,wear);
            float peel=wear*(.32+.31*grain)*smoothstep(.04,.87,scuff);
            base=mix(base,vec3(.061,.059,.052),peel);
            base=mix(base,vec3(.43,.40,.33),chip);
            METALLIC=max(METALLIC,.77*chip);
            ROUGHNESS+=wear*.34;
            CLEARCOAT*=1.-wear;
        }
    } else if (mat==3) {
        METALLIC=.78;
        ROUGHNESS=.26;
    } else if (mat==4) {
        ROUGHNESS=.13;
        METALLIC=.38;
        base+=vec3(.043,.086,.127)*(sky+edge);
        base+=vec3(.047,.064,.085)*smoothstep(.86,.90,ray.y);
        if (wear>.04) {
            float y=original.y-(truck?.44:0.);
            vec2 uv=pane>1.5?vec2(original.x,y):vec2(original.z,y*2.);
            vec2 focal=pane>1.5?vec2(.25,1.):vec2(-.32,2.13);
            float cracks=fracture(uv-focal,wear,1.17,px);
            if (pane<1.5) cracks=max(cracks,fracture(uv-vec2(.41,2.009),wear*.79,4.64,px));
            base=mix(base,vec3(.76,.854,.89),cracks);
            EMISSION+=vec3(.17,.21,.25)*cracks;
            ROUGHNESS+=cracks*.54;
        }
    } else if (mat==5 || mat==6 || mat==9) {
        ROUGHNESS=.18;
        vec3 light=mat==5?(braking?vec3(4.8,.16,.032):vec3(.74,.004,.002)):base*(mat==6?2.1:.48);
        float broken=smoothstep(.24,.95,wear)*step(.38,noise21(floor(original.zy*vec2(18.,12.))));
        if (released) broken=1.;
        base=mix(base,vec3(.022,.017,.017),broken);
        EMISSION=light*(1.-broken);
    } else if (mat==7) {
        float u=clamp((-original.x-2.24)/.70,0.,1.);
        if (drift.x>0. || drift.y>0.) {
            base=mix(vec3(1.),jet_colour(),smoothstep(.06,.76,u));
            EMISSION=base*(4.6-3.35*u);
        } else {
            base=mix(vec3(.64,1.,1.),vec3(.034,.26,1.),smoothstep(.0,.65,u));
            EMISSION=base*(4.2-3.*u);
        }
    } else if (mat==8 || mat==10) {
        ROUGHNESS=.82;
    }
    ALBEDO=base;
}
"""

# One draw for both outlets. A camera-facing glow, a tapered sheath and
# staggered sparks remain readable when the chase camera looks down the jets.
const AFTERGLOW:="""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;
"""+JET+"""
uniform vec2 crush;
varying vec2 coord;
varying flat float intensity;
varying flat int kind;

void vertex() {
    int k=INSTANCE_ID%16;
    float side=INSTANCE_ID<16?-1.:1.;
    vec3 nozzle=exhaust_mount(side,side<0.?crush.x:crush.y);
    vec3 start=(MODELVIEW_MATRIX*vec4(nozzle,1.)).xyz;
    float t=TIME*46.+side*2.3;
    float len=jet_length(t);
    float burst=smoothstep(0.,.135,drift.y);
    vec2 q=VERTEX.xy*2.;
    coord=q;
    kind=k;
    if (k==0) {
        float radius=.26+.048*drift.x+.12*burst+.02*sin(t);
        VERTEX=start+vec3(q*radius,.09);
        intensity=.59+.082*drift.x+.14*burst;
    } else {
        vec3 path=vec3(-1.34*len,0.,0.);
        float width=.13+.032*drift.x+.073*burst;
        intensity=.52+.23*burst;
        if (k>=2) {
            float seed=fract((float(INSTANCE_ID)+.5)*.618034);
            float clock=TIME*(3.6+seed*2.)+seed*11.;
            float age=fract(clock);
            float angle=seed*25.+floor(clock)*2.41;
            vec3 flight=vec3(-(.63+len*1.17),.21+.37*cos(angle),side*(.19+.52*sin(angle)));
            start+=mat3(MODELVIEW_MATRIX)*(flight*age);
            path=flight*.145;
            width=.009+.007*seed;
            intensity=step(float(k),5.+drift.x*2.+burst*4.)*smoothstep(0.,.09,age)*(1.-smoothstep(.46,1.,age));
        }
        vec3 dir=mat3(MODELVIEW_MATRIX)*path;
        vec2 across=vec2(-dir.y,dir.x)/max(length(dir.xy),.001);
        VERTEX=start+dir*(.5+.5*q.x)+vec3(across*width*q.y,0.);
    }
}

void fragment() {
    vec3 light=jet_colour();
    float alpha;
    if (kind==0) {
        float r=dot(coord,coord);
        alpha=exp(-4.*r)*(1.-smoothstep(.64,1.,r));
    } else if (kind==1) {
        float u=.5+.5*coord.x;
        alpha=(1.-smoothstep(.02,1.,abs(coord.y)/max(1.-u*u,.01)))*(1.-smoothstep(.05,1.,u));
    } else {
        light=mix(light,vec3(1.),.3);
        alpha=(1.-smoothstep(.42,1.,abs(coord.y)))*smoothstep(-1.,.65,coord.x);
    }
    ALBEDO=light*1.85;
    ALPHA=alpha*intensity;
}
"""
