// The bulk stays opaque. Only the small overturning sheet transmits its background;
// no screen read, refraction texture or added draw is required.
uniform sampler2D capillary : repeat_enable,filter_linear_mipmap;
uniform sampler2D skydome : source_color,repeat_disable,filter_linear;
uniform sampler2D lather : repeat_enable,filter_linear_mipmap;
uniform vec3 deep_blue : source_color = vec3(.018,.114,.238);
uniform vec3 atlantic : source_color = vec3(.018,.350,.430);
uniform vec3 glass : source_color = vec3(.16,.88,.70);
uniform vec3 sunlight : source_color = vec3(1.,.88,.59);
uniform vec3 spray_white : source_color = vec3(.95,.99,.96);
uniform vec4 wake_marks[6];
uniform float wet_speed=0.;
// Normal, vertical openness/crest, and active breaking are supplied by the actual wave.
varying vec3 sea_p;
varying vec3 sea_n;
varying vec2 crest_break;
varying float crossed_depth;
varying vec2 landing;
#ifdef V3_LIP
varying float lip_visibility;
varying float sheet_u;
varying float over_bulk;
#endif
const vec3 SEA_SUN = vec3(-.25,.285,-.925);
void fragment(){
#ifdef V3_LIP
 if(lip_visibility<.014){discard;}
#endif
 vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-sea_p);
 vec3 base=normalize(sea_n);

 // The water reads at two scales: a broad clear face and the veins of exact
 // whitewater where the airborne sheet falls. Both follow physics, not camera UV.
 vec2 flow=vec2(sea_p.x+.12*sea_p.y,sea_p.z-.73*sea_p.y);
 #ifdef V3_LIP
   // On the falling limb z and height decrease together. Projecting it on
   // the sea plane stretches cellular foam into vertical columns. Unroll the
   // material by distance along the arc instead, including its underside.
   flow=vec2(sea_p.x+.08*sea_p.z,15.*sheet_u+.17*sea_p.x);
 #endif
 vec4 fine=texture(capillary,flow*vec2(.068,.102)+sea_time*vec2(.006,-.018));
 vec3 eddy=texture(lather,flow*vec2(.128,.110)+sea_time*vec2(.008,-.027)).rgb;
 vec2 slope=(fine.rg-.5)*.11+vec2(eddy.b-.50,eddy.g-.5)*.095;
 float orientation=base.y/(abs(base.y)+.06);
 float eye_range=length(INV_VIEW_MATRIX[3].xyz-sea_p);
 float near_detail=1.-smoothstep(12.,75.,eye_range);
 vec4 chop=texture(capillary,flow*vec2(.29,.33)+sea_time*vec2(-.031,-.052));
 slope+=(chop.rg-.5)*.085*near_detail;
 vec3 n=normalize(base+orientation*vec3(slope.x,0.,slope.y));
 float nv=abs(dot(n,eye));
 float fres=.032+.85*pow(1.-nv,4.);
 vec3 refl=reflect(-eye,n);
 vec3 sky=texture(skydome,.5+.5*refl.xz/(1.+max(0.,refl.y))).rgb;
 sky=mix(vec3(.13,.33,.41),sky,smoothstep(.03,.52,refl.y));
 float crest=clamp(crest_break.x,0.,1.), breaking=clamp(crest_break.y,0.,1.);
 float lightface=smoothstep(-.40,.75,orientation*dot(base,SEA_SUN));
 float back=clamp(.5-.5*dot(eye,SEA_SUN),0.,1.);
 float slope_len=length(base.xz);
 float shoal=1.-smoothstep(.10,2.4,crossed_depth);
 // Optical gradient in metres: navy trough, bottle-green wall, then jade
 // transmission through the high face. Do not mix white sky onto its front.
 float upper=crest*crest*(.74+.26*eddy.g);
 vec3 body=mix(deep_blue,atlantic,.13+.38*lightface+.26*upper);
 body=mix(body,glass,upper*(.49+.43*back));
 body=mix(body,mix(vec3(.14,.43,.42),vec3(.39,.64,.56),eddy.g),shoal*.82);
 float reflectivity=fres*smoothstep(-.09,.29,refl.y)*(.24+.76*smoothstep(.1,.85,abs(base.y)));
 vec3 ink=mix(body,sky,reflectivity);
 vec2 film_uv=vec2(.087*sea_p.x+.11*eddy.b,sea_p.z*.038+sea_p.y*.113-sea_time*.032);
 #ifdef V3_LIP
   film_uv.y=sheet_u*1.25-sea_time*.052+.070*eddy.b;
 #endif
 vec3 film=texture(lather,film_uv).rgb;
 float strain=smoothstep(.17,.8,slope_len);
 // In-water filaments bend with sheet u: no downwards screen-space scratches.
 ink=mix(ink,glass,strain*(.027+.15*upper)*smoothstep(.39,.69,film.b));
 #ifdef V3_LIP
   float crown=smoothstep(.045,.30,sheet_u)*(1.-smoothstep(.67,.97,sheet_u));
   float transmission=crown*lip_visibility*(.53+.47*back)*(.61+.39*film.b);
   ink=mix(ink,mix(glass,vec3(.68,.95,.79),film.r*.26),transmission*.48);
 #endif
 float sun=max(dot(refl,normalize(SEA_SUN)),0.);
 float glint=.10*smoothstep(.93,.994,sun)+smoothstep(.991,.9998,sun)*(.28+.55*fine.r);
 // A low sun shines through the *upper rim* as the viewing angle turns
 // toward it; the whole wave must not glow a uniform tropical green.
 float halo=smoothstep(.25,.97,dot(-eye,normalize(SEA_SUN)));
 float rim=(1.-nv)*(1.-nv)*smoothstep(.19,.89,crest)*halo*(.48+.52*eddy.g);
 ink=mix(ink,vec3(.78,.89,.67),rim*.46);
 glint+=rim*rim*.22;
 ink=mix(ink,sunlight,min(glint,.89));
 // Broken golden path towards the low sun.
 float path=pow(sun,42.)*near_detail*smoothstep(.54,.80,chop.r*.55+fine.g*.45);
 ink=mix(ink,sunlight,path*.55);
 // Advected open-cell foam: at reentry, then spreading seaward/shoalward
 // behind the fold. Vary width and density. No solid white horizontal outline.
 float lace=eddy.r*smoothstep(.22,.71,.64*fine.a+.36*film.g);
 float edge=landing.x+1.25*(eddy.g-.50);
 float power=clamp(landing.y,0.,1.);
 float scour=(1.-smoothstep(.06,1.05+1.5*eddy.b,abs(edge)))*power;
 float wash_zone=smoothstep(-.35,.35,edge)*(1.-smoothstep(.6,5.0,edge))*power;
 #ifdef V3_LIP
   // Impact belongs to the lower edge, not the whole curtain standing above it.
   float touchdown=smoothstep(.70,.97,sheet_u);
   scour*=touchdown;wash_zone*=touchdown;
 #endif
 float windcap=upper*(1.-smoothstep(.17,.67,slope_len))*smoothstep(.35,.76,eddy.g)*(.15+.65*lace);
 float foam=max(windcap*.82,smoothstep(.22,.82,breaking)*smoothstep(.25,.78,lace)*.63);
 #ifdef V3_LIP
   float curl=smoothstep(.05,.4,sheet_u)*(1.-smoothstep(.58,.93,sheet_u));
   foam*=1.-.78*curl;
   float crown_shear=smoothstep(.08,.27,sheet_u)*(1.-smoothstep(.44,.67,sheet_u));
   float patches=smoothstep(.34,.72,.69*eddy.g+.31*fine.a);
   // A breaking tip entrains air before it lands. Use the actual free edge
   // of the rolled sheet, not the stationary line of impact on the sea.
   float free_edge=smoothstep(.70,1.0,UV.y)*(1.-smoothstep(.72,.96,sheet_u));
   float finger=smoothstep(.26,.72,.56*film.r+.44*eddy.b);
   float tips=free_edge*lip_visibility*finger;
   foam=max(foam,max(tips*(.30+.68*film.g),crown_shear*lip_visibility*patches*(.18+.78*lace)));
 #endif
 foam=max(foam,scour*(.25+.30*lace+.22*film.g)*smoothstep(.23,.66,eddy.g));
 foam=max(foam,wash_zone*lace*(.48+.38*film.g));
 float swash=(1.-smoothstep(.05,.21,crossed_depth))*smoothstep(.001,.05,crossed_depth);
 foam=max(foam,.63*swash*(.16+.42*lace+.23*fine.b)*smoothstep(.16,.60,eddy.g));
 #ifndef V3_LIP
 // A wake belongs on the bulk face, never overhead on the barrel roof.
 // Paint only the path the board actually took. A turn leaves its old wake on the
 // previous rail; aborted rides drop disconnected marks instead of bridging across land.
 if(distance(sea_p.xz,focus)<17.){
  vec4 last=vec4(focus,sea_time,wet_speed);
  float best=3.,age=2.,energy=0.;
  float spread_noise=.14*(eddy.b-.5)+.09*(fine.a-.5);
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
  float width=.20+age*mix(.48,1.08,energy)+spread_noise;
  float lateral=sqrt(best);
  float collar=1.-smoothstep(.07,.17+.28*age,abs(lateral-width));
  float wash=(1.-smoothstep(.05,max(.11,width),lateral))*(.36+.56*fine.b+.18*eddy.g);
  float fade=smoothstep(.018,.11,age)*(1.-smoothstep(.22,mix(.58,1.08,energy),age));
  foam=max(foam,fade*energy*max(wash*(.65+.35*eddy.r),collar*(.35+.60*eddy.r)));
 }
   float ridge=smoothstep(1.5,3.0,sea_p.y)*(1.-smoothstep(.16,.70,slope_len));
   float torn=smoothstep(.30,.62,eddy.g*.62+chop.b*.38);
   // Read a swell before catching it: a smooth jade crest at the open
   // shoulder, torn whitewater only as the physical breaker starts peeling.
   float peeling=smoothstep(.08,.72,breaking);
   ink=mix(ink,glass,ridge*(1.-peeling)*(.10+.14*torn));
   foam=max(foam,ridge*(.25+.38*torn+.40*lace)*mix(.15,1.,peeling));
   float wall=smoothstep(.22,.75,slope_len)*smoothstep(.35,.92,crest);
   // Do not stretch a texture strongly in the vertical direction:
   // it turns one continuous jade face into a row of painted teeth.
   foam=max(foam,wall*smoothstep(.50,.80,.62*film.r+.38*eddy.r)*(.10+.22*crest)*mix(.40,1.,peeling));
 #endif
 vec3 froth=mix(vec3(.30,.66,.68),spray_white,.38+.45*lightface+.17*eddy.g);
 ink=mix(ink,froth,clamp(foam*1.12,0.,1.));
 #ifndef V3_LIP
   // Sunlit white water on the very top, broken up so it never reads as a painted line.
   float cap=smoothstep(.45,.95,ridge)*smoothstep(.18,.62,eddy.r*.55+film.g*.35+fine.a*.30);
   ink=mix(ink,spray_white,cap*(.14+.68*peeling));
 #endif
 float range=length(sea_p.xz-INV_VIEW_MATRIX[3].xz);
 float horizon=smoothstep(74.,460.,range);
 ALBEDO=mix(ink,vec3(.31,.43,.48),.43*horizon);
 ALBEDO=mix(ALBEDO,vec3(.62,.70,.72),.78*smoothstep(260.,900.,range));
 #ifdef V3_LIP
   // Physically thin at the fold, dense at reentry. Rendering only this local
   // sheet after solid geometry admits the rider, lit opening and coast; an
   // opaque height field still blocks anything genuinely behind solid water.
   float edge_on=1.-nv;
   float thin=smoothstep(.15,.38,sheet_u)*(1.-smoothstep(.50,.75,sheet_u));
   float separation=smoothstep(.015,.42,over_bulk)*smoothstep(.035,.53,lip_visibility);
   // Long paths through the wall absorb instead of showing the island in
   // sharp focus. A little real transmission is confined to the rolled edge.
   float transmitted=thin*(1.-edge_on*edge_on)*(.12+.14*back)*(1.-foam);
   float darkside=(1.-thin)*(.34+.23*edge_on)*(1.-foam)*smoothstep(.07,.38,over_bulk);
   ALBEDO=mix(ALBEDO,deep_blue,darkside);
   ALPHA=(.985-transmitted)*separation*(1.-free_edge*smoothstep(.87,1.,UV.y)*(.24+.54*(1.-finger)));
 #endif
}
