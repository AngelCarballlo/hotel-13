// Opaque water: the colour through a thin, backlit edge is intentionally independent
// of the reflection off its front. No depth copy, screen read or transparent water pass.
uniform sampler2D capillary : repeat_enable,filter_linear_mipmap;
uniform sampler2D skydome : source_color,repeat_disable,filter_linear;
uniform vec3 deep_blue : source_color = vec3(.014,.093,.173);
uniform vec3 atlantic : source_color = vec3(.025,.298,.390);
uniform vec3 glass : source_color = vec3(.112,.689,.660);
uniform vec3 sunlight : source_color = vec3(1.,.89,.67);
uniform vec3 spray_white : source_color = vec3(.91,.967,.92);
uniform vec4 wake_marks[6];
uniform float wet_speed=0.;
// Normal, vertical openness/crest, and active breaking are supplied by the actual wave.
varying vec3 sea_p;
varying vec3 sea_n;
varying vec2 crest_break;
varying float crossed_depth;
#ifdef V3_LIP
varying float lip_visibility;
varying float sheet_u;
#endif
const vec3 SEA_SUN = vec3(-.25,.285,-.925);
void fragment(){
#ifdef V3_LIP
 if(lip_visibility<.014){discard;}
#endif
 vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-sea_p);
 vec3 base=normalize(sea_n);

 vec2 flow=vec2(sea_p.x+.14*sea_p.y,sea_p.z-.48*sea_p.y);
 // Existing mipmapped static grain, shared with the artistic V2 surface. This
 // never receives a simulation upload; the two bands do not translate together.
 vec4 fine=texture(capillary,flow*vec2(.072,.116)+sea_time*vec2(.008,-.020));
 vec4 swell=texture(capillary,(flow.yx*vec2(.021,-.031))+sea_time*vec2(.009,.004));
 vec2 slope=(fine.rg-.5)*.135+(swell.gr-.5)*.112;
 vec3 n=normalize(base+vec3(slope.x,0.,slope.y));
 float nv=abs(dot(n,eye));
 float fres=.042+.86*pow(1.-nv,4.);
 vec3 refl=reflect(-eye,n);
 // Preblurred stereographic projection of the original Atlantic skydome.
 // No inverse trig or 2.5k texture reads per covered water pixel.
 vec2 sky_uv=.5+.5*refl.xz/(1.+max(0.,refl.y));
 vec3 sky=texture(skydome,sky_uv).rgb;
 // A long reflected ray grazes other water before reaching the sky. A soft
 // ocean-coloured horizon prevents a black land stripe along a wave's trough.
 sky=mix(vec3(.18,.37,.45),sky,smoothstep(.02,.48,refl.y));
 float crest=clamp(crest_break.x,0.,1.);
 float breaking=clamp(crest_break.y,0.,1.);
 float back=clamp(.5-.5*dot(eye,SEA_SUN),0.,1.);
 float lightface=smoothstep(-.46,.72,dot(base,SEA_SUN));
 float shallow=1.-smoothstep(0.,18.,max(0.,-sea_p.z));
 vec3 body=mix(deep_blue,atlantic,.48+.41*lightface+.11*shallow);
 // Taller swells are the optical lens. Transmission rises through the thin
 // concave shoulder, interrupted by drifting filaments, not a flat cyan band.
 float screen_slope=length(base.xz);
 float vein=clamp(.24+.54*swell.a+.22*fine.r,0.,1.);
 float path=crest*(.33+.67*crest)*(.53+.47*back)*(.78+.36*vein);
 body=mix(body,atlantic,.29*screen_slope*vein);
 body=mix(body,glass,clamp(.13*shallow+.85*path,0.,1.));
 // Read the sand through a thin wash at the water's edge; open water stays opaque.
 float shoal=1.-smoothstep(.06,1.9,crossed_depth);
 body=mix(body,mix(vec3(.29,.48,.46),vec3(.50,.67,.58),swell.a),shoal*.8);
 // Looking into an upright face sees transmitted water, not white sky.
 float reflectivity=fres*smoothstep(-.10,.34,refl.y)*(.18+.82*smoothstep(.15,.80,abs(base.y)));
 vec3 ink=mix(body,sky,reflectivity);
 float sun=max(dot(refl,normalize(SEA_SUN)),0.);
 float flash=smoothstep(.990,.9997,sun)*(.35+.37*fine.r);
 ink=mix(ink,sunlight,clamp(.13*smoothstep(.93,.994,sun)+flash,0.,.94));
 // Sheet-aligned ribs: small entrained filaments are stretched down the rising
 // face, distinct from horizontal capillaries. Scattering breaks up smoothly;
 // the deep face keeps a little structure even below the brightest sun path.
 float wall=smoothstep(.16,.68,screen_slope);
 vec2 down_face=vec2(.109*sea_p.x+.095*(swell.r-.5),.031*sea_p.y+.014*sea_p.z-.018*sea_time);
 vec4 ribbon=texture(capillary,down_face);
 float strings=smoothstep(.24,.75,.22*ribbon.b+.43*ribbon.r+.35*ribbon.a);
 float wisps=smoothstep(.37,.79,.69*strings+.31*swell.a);
 ink=mix(ink,glass,wall*wisps*(.073+.25*crest));
 ink=mix(ink,deep_blue,wall*(1.-strings)*(.11+.12*crest));
 // Irregular open cells on breaking crests; deep faces remain undisturbed.
 float noise=.56*fine.a+.27*swell.b+.17*fine.r;
 float foam=smoothstep(.62,.95,noise+.32*breaking)*smoothstep(.28,.92,breaking);
 float windcap=smoothstep(.40,.74,.38*ribbon.b+.39*fine.a+.23*swell.r+.07*crest);
 foam=max(foam,.74*crest*windcap*(1.-smoothstep(.19,.64,screen_slope)));
 #ifdef V3_LIP
  // Longitudinal tick marks on a vertical sheet otherwise stretch into enormous
  // stripes. Sheet space is continuous through its turn, with the original
  // world-space sample restored at both seams.
  float curtain=smoothstep(.03,.24,sheet_u)*(1.-smoothstep(.70,.97,sheet_u));
  vec4 film=texture(capillary,vec2(.079*sea_p.x+.006*sea_time,1.14*sheet_u-.035*sea_time));
  float plume=smoothstep(.38,.87,film.b*.4+film.a*.6);
  ink=mix(ink,glass,curtain*(.12+.30*plume));
  foam=mix(foam,.18*plume*breaking,curtain);
 #endif
 float swash=(1.-smoothstep(.08,.27,crossed_depth)) * smoothstep(.005,.055,crossed_depth);
 foam=max(foam,swash*smoothstep(.15,.80,noise));
 // Paint only the path the board actually took. A turn leaves its old wake on the
 // previous rail; aborted rides drop disconnected marks instead of bridging across land.
 if(distance(sea_p.xz,focus)<17.){
  vec4 last=vec4(focus,sea_time,wet_speed);
  float best=3.,age=2.,energy=0.;
  float spread_noise=.14*(swell.r-.5)+.09*(fine.a-.5);
  for(int k=0;k<6;k++){
   vec4 m=wake_marks[k];
   vec2 segment=m.xy-last.xy;
   float len=dot(segment,segment);
   if(len>.006&&len<24.&&m.w*last.w>.04){
    float along=clamp(dot(sea_p.xz-last.xy,segment)/len,0.,1.);
    vec2 sep=sea_p.xz-last.xy-along*segment;
    float dist2=dot(sep,sep);
    if(dist2<best){
     best=dist2;age=sea_time-mix(last.z,m.z,along);energy=mix(last.w,m.w,along);
    }
   }
   last=m;
  }
  float width=.23+.80*age+spread_noise;
  float lateral=sqrt(best);
  float collar=1.-smoothstep(.07,.17+.28*age,abs(lateral-width));
  float wash=(1.-smoothstep(.05,max(.11,width),lateral))*(.36+.56*fine.b+.18*swell.r);
  float fade=smoothstep(.018,.11,age)*(1.-smoothstep(.36,1.08,age));
  foam=max(foam,fade*energy*(.46+.54*noise)*max(wash,.74*collar));
 }
 ink=mix(ink,spray_white,clamp(foam*(.65+.35*lightface),0.,1.));
 float horizon=smoothstep(74.,460.,length(sea_p.xz-INV_VIEW_MATRIX[3].xz));
 ALBEDO=mix(ink,vec3(.31,.43,.48),.43*horizon);
}
