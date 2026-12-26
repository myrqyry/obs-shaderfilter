// Wind Drift Events — seven procedural particle shapes for OBS Shaderfilter
// MIT-inspired wind, tumbling and vortex vocabulary from Profesor Shader (2026):
// https://github.com/profesorshader/shader-wind-driven-falling-leaves-petals-feathers
// This shader uses an independent stateless 2D implementation, not Godot's particle engine.
// Guide, attribution and license: docs/shaders/wind-drift-events/README.md
// Standard Shaderfilter .shader template (Entire Effect OFF).
// No extra textures or framebuffer feedback. Overlay Only outputs premultiplied RGBA.
// On ordinary filtered camera/video, composite is the default to preserve content.

uniform string Wind_About<
 string label="Trigger";
 string widget_type="info";
> = "Burst: disable then enable this filter for each alert. Continuous runs while enabled. For a transparent effect use Shaderfilter Source, or filter a transparent full-frame source.";

uniform int Wind_Mode<
 string label="Playback";
 string widget_type="select";
 int option_0_value=0; string option_0_label="Burst on enable";
 int option_1_value=1; string option_1_label="Continuous";
> = 0;

uniform int Wind_Style<
 string label="Shape";
 string widget_type="select";
 int option_0_value=0; string option_0_label="Sakura petals";
 int option_1_value=1; string option_1_label="Leaves";
 int option_2_value=2; string option_2_label="Feathers";
 int option_3_value=3; string option_3_label="Maple leaves";
 int option_4_value=4; string option_4_label="Maple samaras";
 int option_5_value=5; string option_5_label="Whole blossoms";
 int option_6_value=6; string option_6_label="Snow crystals";
 int option_7_value=7; string option_7_label="Mixed shapes";
> = 0;

uniform int Wind_Count<
 string label="Particle count (GPU cost)";
 string widget_type="slider";
 int minimum=1; int maximum=24; int step=1;
> = 12;

uniform float Wind_Size<
 string label="Particle size";
 string widget_type="slider";
 float minimum=0.003; float maximum=0.045; float step=0.001;
> = 0.016;

uniform float Wind_Fall<
 string label="Fall speed";
 string widget_type="slider";
 float minimum=0.10; float maximum=2.0; float step=0.01;
> = 0.55;

uniform float Wind_Direction<
 string label="Wind direction (degrees)";
 string widget_type="slider";
 float minimum=-180.0; float maximum=180.0; float step=1.0;
> = 20.0;

uniform float Wind_Force<
 string label="Wind force";
 string widget_type="slider";
 float minimum=0.0; float maximum=1.5; float step=0.01;
> = 0.30;

uniform float Wind_Gust<
 string label="Gust variation";
 string widget_type="slider";
 float minimum=0.0; float maximum=1.0; float step=0.01;
> = 0.38;

uniform float Wind_Swirl<
 string label="Swirl";
 string widget_type="slider";
 float minimum=0.0; float maximum=1.0; float step=0.01;
> = 0.22;

uniform float Wind_Tumble<
 string label="Tumbling";
 string widget_type="slider";
 float minimum=0.0; float maximum=2.5; float step=0.01;
> = 0.70;

uniform float Wind_Duration<
 string label="Burst duration (seconds)";
 string widget_type="slider";
 float minimum=1.0; float maximum=15.0; float step=0.25;
> = 5.0;

uniform float Wind_Opacity<
 string label="Opacity";
 string widget_type="slider";
 float minimum=0.0; float maximum=1.0; float step=0.01;
> = 0.80;

uniform float4 Wind_Tint<
 string label="Color tint";
 string widget_type="color";
> = {1.0, 1.0, 1.0, 1.0};

uniform int Wind_Seed<
 string label="Arrangement seed";
 string widget_type="slider";
 int minimum=0; int maximum=999; int step=1;
> = 21;

uniform bool Wind_OverlayOnly<
 string label="Transparent overlay only";
 string widget_type="checkbox";
> = false;

uniform float Wind_Defocus<
 string label="Depth softening";
 string group="Optics";
 string widget_type="slider";
 float minimum=0.0; float maximum=1.0; float step=0.01;
> = 0.0;

uniform float Wind_Halo<
 string label="Dark contrast halo";
 string group="Optics";
 string widget_type="slider";
 float minimum=0.0; float maximum=1.0; float step=0.01;
> = 0.0;

uniform bool Wind_LinearBlend<
 string label="Blend in linear light (SDR sRGB input)";
 string group="Optics";
 string tooltip="For SDR sRGB input only. OBS controls the final blend of an overlay into the scene.";
> = false;

#define WIND_MAX_PARTICLES 24
#define WIND_PI 3.14159265358979323846
#define WIND_TAU 6.28318530717958647692

float windHash(float2 key, float stream) {
 float3 h=frac(float3(key.x,key.y,key.x+stream)*float3(0.1031,0.11369,0.13787)+stream*0.019);
 h+=dot(h,h.yzx+19.19);
 return frac((h.x+h.y)*h.z);
}

float windBlossomLobes(float2 q, float r) {
 if (r<=0.00001) return 0.5;
 // cos(5a) from cos(a), without atan2 or an angular trig call.
 float c=clamp(-q.y/r,-1.0,1.0);
 float c2=c*c;
 return saturate(0.5+0.5*c*(5.0+c2*(16.0*c2-20.0)));
}

float windSegment(float2 p, float2 a, float2 b) {
 float2 ab=b-a;
 return length(p-a-ab*saturate(dot(p-a,ab)/max(dot(ab,ab),0.000001)));
}

float2 windMapleEdge(float2 p, float2 a, float2 b, float2 state) {
 state.x=min(state.x,windSegment(p,a,b));
 if ((a.y>p.y)!=(b.y>p.y)) {
   float crossing=a.x+(p.y-a.y)*(b.x-a.x)/(b.y-a.y);
   if (p.x<crossing) state.y=1.0-state.y;
 }
 return state;
}

float windMaple(float2 q) {
 float2 p=float2(abs(q.x+0.09*q.y*q.y),q.y);
 float2 d=float2(2.0,0.0);
 // Right half of a pointed five-lobe outline. No edge on the fold axis.
 d=windMapleEdge(p,float2(0.0,-0.98),float2(0.24,-0.42),d);
 d=windMapleEdge(p,float2(0.24,-0.42),float2(0.60,-0.64),d);
 d=windMapleEdge(p,float2(0.60,-0.64),float2(0.48,-0.19),d);
 d=windMapleEdge(p,float2(0.48,-0.19),float2(0.95,-0.20),d);
 d=windMapleEdge(p,float2(0.95,-0.20),float2(0.70,0.10),d);
 d=windMapleEdge(p,float2(0.70,0.10),float2(0.80,0.20),d);
 d=windMapleEdge(p,float2(0.80,0.20),float2(0.28,0.47),d);
 d=windMapleEdge(p,float2(0.28,0.47),float2(0.0,0.39),d);
 return min(lerp(d.x,-d.x,d.y),windSegment(p,float2(0.0,0.28),float2(0.0,0.88))-0.044);
}

// Shape coordinates: y=-1 at top, +1 at bottom; x is horizontal.
// Each profile has a physically distinct silhouette, not a generic circle.
float windSilhouette(float2 q, int style, float2 aa) {
 float y=abs(q.y);
 if (y >= 1.0 + aa.y) return 0.0;
 float width=0.0;
 if (style == 0) {
   // Rounded lobes taper to an offset attachment point.
   float taper=sqrt(max(0.0,1.0-y*y));
   q.x+=0.13*q.y+0.055*q.y*q.y;
   width=0.88*taper*(0.89-0.36*q.y);
   float notch=0.28*(1.0-smoothstep(0.0,0.34,abs(q.x+0.055)));
   float cut=smoothstep(-0.98+notch-aa.y,-0.98+notch+aa.y,q.y);
   return cut*(1.0-smoothstep(width-aa.x,width+aa.x,abs(q.x)))*
          smoothstep(0.0,aa.x,width);
 } else if (style == 1) {
   // Pointed blade, gently serrated, with a short stem at the base.
   float taper=saturate(1.0-abs((q.y+0.10)*1.15));
   float tooth=frac((q.y+1.0)*4.8+(q.x<0.0?0.40:0.0));
   float serration=lerp(0.16,0.025,smoothstep(0.03,0.18,aa.y));
   width=0.64*pow(taper,0.78)*(1.0-serration*(1.0-abs(2.0*tooth-1.0)));
   width=max(width,0.043*smoothstep(0.55,0.74,q.y));
   q.x+=0.12*q.y*q.y;
 } else if (style == 2) {
   // Bent feather: asymmetric vanes, tapered tip and exposed quill.
   float taper=saturate(1.0-abs((q.y+0.15)*1.18));
   q.x-=0.25*q.y*q.y;
   float barb=abs(2.0*frac((q.y-0.55*abs(q.x))*6.0)-1.0);
   float split=0.24*smoothstep(0.65,1.0,barb)*(1.0-smoothstep(0.05,0.19,aa.y));
   width=(q.x<0.0?0.29:0.47)*sqrt(taper)*(1.0-split);
   width=max(width,0.042*smoothstep(0.51,0.69,q.y));
 } else if (style == 3) {
   float blur=lerp(aa.y,aa.x,0.4);
   return 1.0-smoothstep(-blur,blur,windMaple(q));
 } else if (style == 4) {
   // Samara: an off-center seed pod anchors a curved papery wing.
   float wingY=(q.y+0.32)*1.65;
   float wingX=q.x-0.09-0.30*wingY*wingY+0.13*wingY;
   float wing=length(float2(wingX*2.7,wingY))-1.0;
   float pod=length((q-float2(-0.10,0.42))*float2(4.2,2.5))-1.0;
   float join=windSegment(q,float2(0.13,0.06),float2(-0.10,0.46))-0.12;
   float d=min(min(wing*0.36,pod*0.24),join);
   float blur=lerp(aa.y,aa.x,0.45);
   return 1.0-smoothstep(-blur,blur,d);
 } else if (style == 5) {
   // Five rounded, slightly overlapping petals around a separate center.
   float radius=length(q);
   float lobes=windBlossomLobes(q,radius);
   float rim=0.53+0.40*smoothstep(0.0,1.0,lobes);
   float blur=lerp(aa.y,aa.x,0.5);
   return 1.0-smoothstep(rim-blur,rim+blur,radius);
 } else {
   // Fold into one of six identical arms, then give it two pairs of forks.
   float2 p=abs(q);
   float2 diagonal=float2(p.x*0.8660254+p.y*0.5,abs(p.x*0.5-p.y*0.8660254));
   float2 arm=(p.y>=diagonal.x)?p.yx:diagonal;
   float d=windSegment(arm,float2(0.0,0.0),float2(0.95,0.0))-0.054;
   d=min(d,windSegment(arm,float2(0.39,0.0),float2(0.60,0.19))-0.044);
   d=min(d,windSegment(arm,float2(0.61,0.0),float2(0.78,0.15))-0.038);
   float blur=lerp(aa.y,aa.x,0.5);
   return 1.0-smoothstep(-blur,blur,d);
 }
 float edge=1.0-smoothstep(width-aa.x,width+aa.x,abs(q.x));
 float cap=1.0-smoothstep(1.0-aa.y,1.0+aa.y,y);
 return edge*cap*smoothstep(0.0,aa.x,width);
}

float3 windSurface(float2 q, int style, float aa) {
 float fine=1.0-smoothstep(0.035,0.15,aa);
 if (style == 0) {
   float cup=smoothstep(-0.58,0.82,q.y+0.3*q.x*q.x);
   float curl=1.0-smoothstep(0.10,0.62,abs(q.x+0.17*q.y));
   return lerp(float3(1.0,0.87,0.90),float3(0.89,0.45,0.59),cup)*(0.90+0.10*curl);
 }
 if (style == 1 || style == 2 || style == 3) {
   float x=q.x+0.12*q.y*q.y;
   if (style == 2) x=q.x-0.25*q.y*q.y;
   float midrib=1.0-smoothstep(0.022,0.035+aa,abs(x));
   float veins=1.0-smoothstep(0.03,0.24,abs(frac((q.y-abs(x)*0.74)*3.7)-0.5));
   if (style == 2) veins=0.5+0.5*cos((q.y-abs(x)*0.55)*37.7);
   if (style == 3) {
     float2 p=float2(abs(q.x+0.09*q.y*q.y),q.y);
     float forks=min(windSegment(p,float2(0.0,0.33),float2(0.55,-0.56)),
                     windSegment(p,float2(0.0,0.33),float2(0.84,-0.19)));
     veins=1.0-smoothstep(0.014,0.025+aa,forks);
   }
   float light=0.75+0.14*smoothstep(-0.45,0.24,-x)+fine*(veins*0.09+midrib*0.18);
   if (style == 1) return saturate(float3(0.84,0.69,0.38)*light);
   if (style == 2) return saturate(float3(0.99,0.95,0.85)*light);
   return saturate(lerp(float3(0.99,0.61,0.23),float3(0.85,0.24,0.10),saturate(-q.y+0.28))*light);
 }
 if (style == 4) {
   float seed=smoothstep(0.14,0.46,q.y);
   float grain=0.5+0.5*cos((q.x+0.38*q.y*q.y)*57.0);
   return lerp(float3(0.87,0.68,0.37)*(0.91+fine*grain*0.09),float3(0.49,0.31,0.15),seed);
 }
 if (style == 5) {
   float r=length(q);
   float core=1.0-smoothstep(0.15,0.23+aa,r);
   float crease=windBlossomLobes(q,r);
   float3 petals=lerp(float3(0.79,0.47,0.63),float3(1.0,0.92,0.97),smoothstep(0.10,0.85,r));
   return lerp(petals*(0.87+0.13*crease),float3(0.99,0.73,0.26),core);
 }
 return lerp(float3(0.64,0.82,1.0),float3(0.95,0.98,1.0),1.0-saturate(length(q)*0.68));
}

float windEncodeSRGB(float c) {
 return (c<=0.0031308)?12.92*c:1.055*pow(max(c,0.0),1.0/2.4)-0.055;
}

float4 windComposite(float2 uv, float3 rgb, float alpha) {
 if (!Wind_OverlayOnly) {
   // Shaderfilter's default DrawAlphaDivide input is already straight RGB.
   float4 original=image.Sample(textureSampler,uv);
   if (alpha<=0.0) return float4(original.rgb*original.a,original.a);
   float remaining=original.a*(1.0-alpha);
   float3 background=original.rgb;
   if (Wind_LinearBlend) background=srgb_nonlinear_to_linear(background);
   rgb+=background*remaining;
   alpha+=remaining;
 }
 if (Wind_LinearBlend && alpha>0.0) {
   float3 straight=rgb/alpha;
   rgb=float3(windEncodeSRGB(straight.r),windEncodeSRGB(straight.g),windEncodeSRGB(straight.b))*alpha;
 }
 return float4(rgb,alpha);
}

float4 mainImage(VertData v_in) : TARGET
{
 float2 uv=v_in.uv;
 bool burst=Wind_Mode==0;
 float t=max(0.0, burst ? elapsed_time_enable : elapsed_time);
 float duration=max(Wind_Duration,1.0);
 float opacity=saturate(Wind_Opacity*Wind_Tint.a);
 float burstFade=burst ? 1.0-smoothstep(duration*0.78,duration,t) : 1.0;
 float3 colorSum=float3(0.0,0.0,0.0);
 if (Wind_Count<=0 || opacity<=0.0 || burstFade<=0.0 || (burst && t<=0.0))
   return windComposite(uv,colorSum,0.0);

 float height=max(uv_size.y,1.0);
 float aspect=max(uv_size.x/height,0.01);
 float2 p=float2(uv.x*aspect,uv.y);
 float fall=max(Wind_Fall,0.1);
 float windAngle=Wind_Direction*(WIND_PI/180.0);
 float horizontalWind=cos(windAngle)*Wind_Force*0.105;
 float verticalForce=sin(windAngle)*Wind_Force*0.035;
 int selectedStyle=clamp(Wind_Style,0,7);
 int count=clamp(Wind_Count,1,WIND_MAX_PARTICLES);
 float invCount=1.0/float(count);
 float releaseWindow=min(0.42,duration*0.20)*invCount;
 float gustPhase=fmod(t,WIND_TAU/1.7)*1.7;
 float halo=saturate(Wind_Halo);
 float defocus=saturate(Wind_Defocus);
 float support=(halo>0.0)?2.7:2.15;
 float alpha=0.0;
 // Strict bound (24 candidates per output pixel). Each particle uses stateless position
 // evaluation from index, seed and time. No hidden simulation state.
 [loop]
 for (int i=0;i<WIND_MAX_PARTICLES;i++) {
   if (i>=count || alpha>=0.999) break;
   // Step by three to scatter the seven shapes through each seeded release.
   int style=selectedStyle;
   if (selectedStyle==7) {
     int slot=i*3+max(Wind_Seed,0);
     style=slot-7*(slot/7);
   }
   float styleFall=(style==2 || style==6)?0.72:((style==0 || style==5)?0.89:1.0);
   float styleSpin=(style==2 || style==6)?0.48:((style==1 || style==4)?1.45:0.82);
   float2 key=float2(float(i)+1.0,float(Wind_Seed)+1.0);
   float h0=windHash(key,1.0);
   float h2=windHash(key,27.0);
   // Disjoint strata: jitter cannot move a rear particle in front.
   float nearWeight=1.0-(float(i)+lerp(0.12,0.88,h2))*invCount;
   float depth=lerp(0.60,1.30,nearWeight);
   float size=Wind_Size*depth;
   // Optical settings must not change trajectories or respawn periods.
   float pad=size*2.7;
   float speed=0.45*fall*styleFall*lerp(0.76,1.24,h2);
   float verticalWind=clamp(verticalForce,-speed*0.45,speed*0.45);
   speed+=verticalWind;
   float age=0.0;
   float eventFade=burstFade;
   float startY=-pad;
   if (burst) {
     // Stagger the release, but seed particles in the upper frame so the
     // alert starts promptly even at slow fall speeds or short durations.
     float delay=releaseWindow*(float(i)+h0);
     age=t-delay;
     if (age<=0.0) continue;
     startY=lerp(0.035,0.21,windHash(key,109.0));
     eventFade*=smoothstep(0.0,0.12,age);
   } else {
     // Loop from above the frame to below it. Burst duration does not
     // affect the speed or spacing of the continuous field.
     float travel=(1.0+2.0*pad)/speed;
     age=frac(fmod(t,travel)/travel+h0)*travel;
   }
   float y=startY+speed*age;
   if (abs(p.y-y)>size*support) continue;
   float h1=windHash(key,12.0);
   float h3=windHash(key,43.0);
   float h4=windHash(key,72.0);
   float phase=gustPhase+h3*8.5;
   float gust=Wind_Gust*0.07*(
     sin(phase)-sin(phase-age*1.7));
   float swirl=Wind_Swirl*0.075*(
     sin(age*2.2+h4*WIND_TAU)-sin(h4*WIND_TAU));
   float x=(0.03+0.94*h1)*aspect+horizontalWind*age+gust+swirl;
   if (style==2) x+=0.026*(sin(age*3.8+h3*WIND_TAU)-sin(h3*WIND_TAU));
   // Wrap only after the entire sprite clears the horizontal edge.
   float span=aspect+2.0*pad;
   x=frac((x+pad)/span)*span-pad;
   float2 center=float2(x,y);
   float2 particleLocal=(p-center)/max(size,0.0005);
   // Early reject before trigonometric shape evaluation.
   if (dot(particleLocal,particleLocal)>support*support) continue;
   float spin=Wind_Tumble*styleSpin*(0.8+1.5*h3)*age + h4*WIND_TAU;
   float cs=cos(spin),sn=sin(spin);
   float2 q=float2(cs*particleLocal.x+sn*particleLocal.y,-sn*particleLocal.x+cs*particleLocal.y);
   // Edge-on foreshortening makes shapes tumble as they fall.
   float minFront=(style==5 || style==6)?0.62:0.28;
   float front=lerp(minFront,1.0,abs(cos(spin*0.83+windHash(key,109.0)*5.0)));
   q.x/=front;
   float aa=clamp(1.2/(max(size,0.001)*height),0.014,0.22);
   aa+=defocus*0.24*abs(nearWeight-0.52);
   float2 edgeAA=float2(min(aa/front,0.55),aa);
   float strength=opacity*eventFade*(0.58+0.42*nearWeight);
   float a=saturate(windSilhouette(q,style,edgeAA)*strength);
   float haloAlpha=0.0;
   if (halo>0.0 && a<0.997) {
     // Shift the shadow down in screen space before evaluating its mask.
     float2 offset=float2(sn/front,cs)*0.13;
     haloAlpha=windSilhouette(q-offset,style,edgeAA+float2(0.11/front,0.11))*halo*0.55*strength;
   }
   float transmittance=1.0-alpha;
   if (a>0.0) {
     float shade=0.79+0.21*abs(cos(spin*0.67+h3*3.0));
     float3 pigment=Wind_Tint.rgb*shade*windSurface(q,style,aa/front);
     if (Wind_LinearBlend) pigment=srgb_nonlinear_to_linear(pigment);
     colorSum+=transmittance*a*pigment;
   }
   alpha+=transmittance*(a+(1.0-a)*haloAlpha);
 }
 return windComposite(uv,colorSum,saturate(alpha));
}
