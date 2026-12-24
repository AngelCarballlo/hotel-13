// The bulk stays opaque. Only the small overturning sheet transmits its background;
// no screen read, refraction texture or added draw is required.
uniform sampler2D capillary : repeat_enable,filter_linear_mipmap;
uniform sampler2D skydome : source_color,repeat_disable,filter_linear;
uniform sampler2D lather : repeat_enable,filter_linear_mipmap;
uniform vec3 deep_blue : source_color = vec3(.014,.092,.19);
uniform vec3 atlantic : source_color = vec3(.015,.38,.48);
uniform vec3 glass : source_color = vec3(.155,.84,.725);
uniform vec3 sunlight : source_color = vec3(1.,.88,.59);
uniform vec3 spray_white : source_color = vec3(.95,.99,.96);
uniform vec2 light_style = vec2(0.);
#ifndef V3_LIP
varying float crest_distance;
varying float packet_edge;
uniform vec2 board_motion = vec2(0.);
uniform vec4 entry_mark = vec4(0.,0.,-10.,0.);
uniform vec4 wake_marks[6];
uniform float wet_speed=0.;
#endif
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
 vec3 to_camera=INV_VIEW_MATRIX[3].xyz-sea_p;
 float eye_range=length(to_camera);
 vec3 eye=to_camera/max(eye_range,.0001);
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
 // Stretched capillary bands travel up the wall while the swell runs ashore.
 vec2 wind=vec2(.52*sea_p.x+.23*sea_p.z,.32*sea_p.z-.94*sea_p.y);
 vec4 combing=texture(capillary,wind*.53+vec2(.11,.29)*sea_time+.06*eddy.bg);
 float orientation=base.y/(abs(base.y)+.06);

 float near_detail=1.-smoothstep(12.,75.,eye_range);
 // Cross-cut capillaries. Independent scales and currents keep the sun
 // track broken, without adding texture samples or displacing the hull.
 vec2 strand=vec2(dot(flow,vec2(.83,.56)),dot(flow,vec2(-.56,.83)));
 vec4 chop=texture(capillary,strand*vec2(.26,.46)+sea_time*vec2(-.023,-.067)+.038*eddy.gb);
 slope+=((chop.rg-.5)*.18+(combing.rg-.5)*.125)*near_detail;
 slope*=.42+.58*(1.-smoothstep(42.,172.,eye_range));
 vec3 n=normalize(base+orientation*vec3(slope.x,0.,slope.y));
 float nv=min(1.,abs(dot(n,eye)));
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
 // Sun flecks and tint in shallow water reveal sand through a thin wash.
 float caustic=1.-smoothstep(.012,.065,abs(eddy.b+.28*fine.g+.14*chop.b-.74));
 body+=vec3(.13,.15,.09)*caustic*shoal*near_detail;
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
 // Moving shadow below the overhang and shafts through the rolled lip.
 // landing.x measures distance from the *current* point of reentry.
 float fold=smoothstep(-8.,-3.,landing.x)*(1.-smoothstep(-1.,1.4,landing.x))*clamp(landing.y,0.,1.);
 float threads=smoothstep(.42,.79,.64*film.b+.36*eddy.g);
 #ifdef V3_LIP
   float under=smoothstep(.02,.31,sheet_u)*(1.-smoothstep(.35,.8,sheet_u));
   ink=mix(ink,vec3(.17,.8,.69),under*(.07+.22*threads)*back);
 #else
   ink=mix(ink,deep_blue,fold*(.31-.16*threads));
   ink+=vec3(.11,.18,.13)*fold*threads*upper;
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
 ink=mix(ink,sunlight,path*.56);
 float sparkle=smoothstep(.978,.9996,sun)*smoothstep(.48,.74,chop.b)*near_detail;
 ink+=vec3(.38,.34,.25)*sparkle;
 // Advected open-cell foam: at reentry, then spreading seaward/shoalward
 // behind the fold. Vary width and density. No solid white horizontal outline.
 float lace=eddy.r*smoothstep(.22,.71,.64*fine.a+.36*film.g);
 float grains=smoothstep(.30,.60,.65*eddy.g+.35*fine.a);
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
   // Aerated fingers wind around the edge before the sheet lands.
   float curtain=smoothstep(.42,.72,sheet_u)*(1.-smoothstep(.86,1.,sheet_u));
   foam=max(foam,curtain*lip_visibility*smoothstep(.37,.73,.68*eddy.r+.32*film.g)*(.28+.58*lace));
   // Far enough to read as spindrift, close enough to break up into small
   // pockets of air. The underside remains clear through the turning arc.
   float plume=smoothstep(.42,.93,UV.y)*(1.-smoothstep(.64,.99,sheet_u));
   foam=max(foam,plume*lip_visibility*(.26+.65*grains+.24*lace));
   // Water entrains air down the lip. Use the curved surface coordinate
   // so the toe stays white from inside and outside the tube.
   float tumble=sheet_u+.12*(film.b-.5)+.08*(chop.g-.5);
   float froth_line=smoothstep(.48,.91,tumble)*smoothstep(.20,.75,lip_visibility);
   float white_tip=1.-smoothstep(.06,.32,tumble);
   foam=max(foam,(.20+.50*grains+.29*lace+.23*film.b)*max(froth_line,.72*white_tip));
   foam=max(foam,max(tips*(.30+.68*film.g),crown_shear*lip_visibility*patches*(.18+.78*lace)));
 #endif
 float frothing=smoothstep(.10,.56,.58*eddy.g+.42*film.r);
 foam=max(foam,scour*(.45+.40*lace+.29*film.g)*frothing);
 foam=max(foam,wash_zone*lace*(.48+.38*film.g));
 #ifndef V3_LIP
   // Collapsed crests carry turbulent water across the inner sandbar.
   // Flow is phase locked to the incident wave, including the lateral peel.
   float foam_age=crest_distance+.86*(eddy.g-.5)+.82*(chop.g-.5);
   float inside=smoothstep(-27.,-12.,sea_p.z)*(1.-smoothstep(-2.,4.,sea_p.z));
   float spill=smoothstep(-12.,-1.,foam_age)*(1.-smoothstep(.0,3.8,foam_age));
   float aeration=smoothstep(.22,.62,.40*eddy.g+.26*film.b+.19*chop.g+.15*combing.a);
   float mottled=.34+.41*aeration+.32*lace;
   inside*=1.-smoothstep(14.,19.,packet_edge);
   foam=max(foam,inside*spill*mottled);
   foam=max(foam,inside*(1.-smoothstep(.18,1.42,abs(foam_age-2.)))*(.54+.5*aeration));
   // White water at the toe spreads along the wall and settles in streaks.
   float surge=smoothstep(-3.2,-.25,edge)*(1.-smoothstep(.1,7.8,edge));
   float crushed=smoothstep(-30.,-19.,sea_p.z)*(1.-smoothstep(-13.,-4.,sea_p.z));
   foam=max(foam,crushed*smoothstep(.65,5.,sea_p.y)*(.24+.43*aeration+.32*lace));
   foam=max(foam,surge*power*(.32+.51*aeration+.22*combing.b));
 #else
   float broken=smoothstep(.31,.67,eddy.g*.61+combing.a*.39);
   float floss=smoothstep(.38,.87,sheet_u+.21*(eddy.b-.5));
   float frothy=smoothstep(.22,.82,sheet_u+.21*(film.b-.5));
   foam=max(foam,floss*lip_visibility*(.32+.57*broken+.35*lace));
   foam=max(foam,frothy*(.42+.37*grains+.24*film.b));
   float ragged=UV.y+.16*(eddy.b-.5)+.12*(chop.g-.5);
   foam=max(foam,smoothstep(.46,.93,ragged)*(.46+.51*grains));
 #endif
 float swash=(1.-smoothstep(.06,.33,crossed_depth))*smoothstep(.0,.027,crossed_depth);
 float rivulets=smoothstep(.23,.59,.65*eddy.g+.35*chop.g);
 foam=max(foam,swash*(.38+.55*lace+.36*fine.b)*rivulets);
 #ifndef V3_LIP
 // A wake belongs on the bulk face, never overhead on the barrel roof.
 // Paint only the path the board actually took. A turn leaves its old wake on the
 // previous rail; aborted rides drop disconnected marks instead of bridging across land.
 vec2 from_board=sea_p.xz-focus;
 if(dot(from_board,from_board)<289.){
  // The board interrupts the reflected sky. Only a moving wet hull casts
  // this short contact shadow. A landing leaves its own expanding ring.
  vec2 nose=board_motion/max(.1,length(board_motion));
  vec2 local=vec2(dot(from_board,nose),dot(from_board,vec2(-nose.y,nose.x)));
  float hull=1.-smoothstep(.26,1.3,dot(local*vec2(.8,2.4),local*vec2(.8,2.4)));
  ink*=1.-.39*hull*smoothstep(.03,.24,wet_speed);
  float seconds=sea_time-entry_mark.z;
  if(seconds>0. && seconds<1.1 && entry_mark.w>0.){
   float radius=length(sea_p.xz-entry_mark.xy)-.24*(eddy.g-.5);
   float rim_dist=abs(radius-(.18+seconds*(3.25-1.2*seconds)));
   float ring=1.-smoothstep(.055,.28+.36*seconds,rim_dist);
   foam=max(foam,entry_mark.w*ring*(1.-smoothstep(.21,1.1,seconds))*(.46+.72*lace));
  }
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
  age=max(0.,age);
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
   foam=max(foam,ridge*(.28+.48*torn+.50*lace)*mix(.15,1.,peeling));
   float fringe=smoothstep(.28,.92,crest)*peeling*(1.-smoothstep(.38,.83,slope_len));
   foam=max(foam,fringe*smoothstep(.22,.6,film.r+.18*chop.g)*(.38+.55*torn));
   // Distance in metres from the instantaneous crest gives a continuous
   // windward fringe even when the peak falls between two mesh rows.
   float distance_m=crest_distance-.39+.94*(film.g-.5)+.52*(chop.g-.5);
   float reach=1.28+1.69*grains+1.13*peeling;
   float comb=(1.-smoothstep(.06,reach,abs(distance_m)))*(1.-smoothstep(12.,19.,packet_edge));
   float rim_foam=comb*(.57+.48*grains+.38*lace)*smoothstep(1.6,6.6,sea_p.y);
   foam=max(foam,rim_foam*(.86+.14*peeling));
   float wall=smoothstep(.22,.75,slope_len)*smoothstep(.35,.92,crest);
   // Do not stretch a texture strongly in the vertical direction:
   // it turns one continuous jade face into a row of painted teeth.
   float flecks=smoothstep(.46,.79,.64*film.r+.36*eddy.r);
   foam=max(foam,wall*flecks*(.16+.30*crest)*mix(.45,1.,peeling));
   float striae=smoothstep(.41,.70,.65*eddy.g+.35*chop.g);
   ink+=vec3(.11,.12,.08)*wall*striae*(.36+.64*near_detail);
 #endif
 float veins=smoothstep(.41,.70,combing.g*.6+chop.r*.4);
 ink+=vec3(.04,.085,.075)*strain*near_detail*veins;
 ink+=vec3(.60,.54,.42)*smoothstep(.987,.9996,sun)*veins;
 vec3 froth=mix(vec3(.30,.66,.68),spray_white,.38+.45*lightface+.17*eddy.g);
 ink=mix(ink,froth,clamp(foam*1.12,0.,1.));
 #ifndef V3_LIP
   // Sunlit white water on the very top, broken up so it never reads as a painted line.
   float cap=smoothstep(.45,.95,ridge)*smoothstep(.18,.62,eddy.r*.55+film.g*.35+fine.a*.30);
   ink=mix(ink,spray_white,cap*(.14+.68*peeling));
 #endif
 float horizon=smoothstep(70.,400.,eye_range);
 ALBEDO=mix(ink,vec3(.31,.43,.48),.43*horizon);
 ALBEDO=mix(ALBEDO,vec3(.62,.70,.72),.78*smoothstep(240.,800.,eye_range));
 // Match the coast's key/fill balance, including the reflected sky.
 vec3 warmth=vec3(1.09,.92,.78)*ALBEDO+vec3(.16,.043,.005)*(reflectivity+.45*glint);
 vec3 dusk=vec3(.49,.70,.90)*ALBEDO+vec3(.036,.016,.06)*fres;
 ALBEDO=mix(mix(ALBEDO,warmth,light_style.x),dusk,light_style.y);
 #ifdef V3_LIP
   // Physically thin at the fold, dense at reentry. Rendering only this local
   // sheet after solid geometry admits the rider, lit opening and coast; an
   // opaque height field still blocks anything genuinely behind solid water.
   float edge_on=1.-nv;
   float thin=smoothstep(.15,.38,sheet_u)*(1.-smoothstep(.50,.75,sheet_u));
   float separation=smoothstep(.015,.42,over_bulk)*smoothstep(.035,.53,lip_visibility);
   // Long paths through the wall absorb instead of showing the island in
   // sharp focus. A little real transmission is confined to the rolled edge.
   float clarity=1.-clamp(foam,0.,1.);
   float transmitted=thin*(1.-edge_on*edge_on)*(.12+.14*back)*clarity;
   float darkside=(1.-thin)*(.34+.23*edge_on)*clarity*smoothstep(.07,.38,over_bulk);
   ALBEDO=mix(ALBEDO,deep_blue,darkside);
   ALPHA=(.985-transmitted)*separation*(1.-free_edge*smoothstep(.87,1.,UV.y)*(.24+.54*(1.-finger)));
 #endif
}
