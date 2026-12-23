// Surf-poster daylight using the actual surface normal, water depth, open lip
// and the transported impact footprint. World-sized strokes; no color reduction,
// camera buffer, animated hash, fine normal noise or fake wave geometry.
uniform vec4 abyss : source_color=vec4(.055,.218,.36,1.);
uniform vec4 blue : source_color=vec4(.078,.391,.53,1.);
uniform vec4 jade : source_color=vec4(.13,.617,.665,1.);
uniform vec4 mint : source_color=vec4(.395,.777,.726,1.);
uniform vec4 mist : source_color=vec4(.64,.803,.775,1.);
uniform vec4 spume : source_color=vec4(.928,.955,.843,1.);
uniform vec4 honey : source_color=vec4(.995,.885,.650,1.);
uniform float whitecaps=0.;
void fragment() {
	vec3 v=normalize(INV_VIEW_MATRIX[3].xyz-world_p);
	vec3 n=normalize(face_normal);
	float depth=max(0.,hydro_length);
	float roof=roof_contact;
	float aeration=breaker_data.r;
	float free_lip=0.;
	float tip=0.;
#ifdef V2_LIP
	free_lip=sheet_contact?sea_detached_film(sheet_distances.x,hydro_length,beach_flow):1.;
	depth=mix(max(0.,sheet_distances.y),3.0,free_lip);
	roof=free_lip*(1.-breaker_data.a);
	tip=smoothstep(.74,.97,breaker_data.b)*free_lip*smoothstep(.018,.28,aeration);
#else
	if(hydro_length>=0. && depth<.008){discard;}
#endif
	vec2 p=world_p.xz+world_p.y*vec2(.17,-.53);
	// Broad oblique ripples follow the water. Subpixel ripples vanish at distance.
	float stroke=sin(.83*p.x+2.10*p.y-ocean_time*1.03+.70*sin(.22*p.x+.51*p.y-ocean_time*.31));
	float crosswave=sin(-.42*p.x+.94*p.y+ocean_time*.69);
	float near_ripple=1.-smoothstep(.17,.8,length(fwidth(p)));
	vec3 bend=vec3(.032*crosswave,0.,.057*stroke)*near_ripple;
	vec3 normal=normalize(n+bend);
	vec3 sun=normalize(vec3(-.257,.285,-.953));
	float light=dot(normal,sun)*.5+.5;
	float steep=1.-clamp(normal.y,0.,1.);
	float eye=abs(dot(v,normal));
	// Navy pool, jade shoulder, a luminous thin lip rather than a solid flat wall.
	vec3 ink=mix(abyss.rgb,blue.rgb,.36+.58*light);
	ink=mix(ink,jade.rgb,smoothstep(.43,.88,light)*.6+.12*(1.-roof));
	ink=mix(ink,mint.rgb,(1.-smoothstep(.2,4.2,depth))*.65);
	ink=mix(ink,jade.rgb,.55*free_lip*(1.-roof));
	ink=mix(ink,mint.rgb,(.22+.42*light)*free_lip*(1.-roof)*smoothstep(.12,.89,breaker_data.b));
	ink=mix(ink,abyss.rgb,.57*roof);
	// Long reflections graduate toward the horizon; no speckling or screen dithering.
	float horizon=1.-smoothstep(.025,.43,eye);
	vec3 refl=reflect(-v,normal);
	ink=mix(ink,mist.rgb,horizon*(.38+.10*light)*(1.-.7*roof));
	float sunlit=dot(refl,sun);
	float glow=smoothstep(.978,.999,sunlit)*(.66+.34*near_ripple)*(1.-.72*free_lip);
	ink=mix(ink,honey.rgb,glow*(.36+.32*smoothstep(.24,.76,stroke))*(1.-roof));
	// A big, diffuse subsurface ribbon gives the face depth, not contour lines.
	// Curving, broken sky streaks on the moving face: a long taper, not a row
	// of equally spaced stripes. Outside the cuff they flatten with the swell.
	float swept=p.y*1.35+p.x*.19+world_p.y*.45-ocean_time*.53;
	float packet=sin(.44*p.x+.19*p.y+sin(.22*p.x-.36*p.y)+ocean_time*.22);
	float folded=sin(swept+.89*sin(p.x*.31+.16*p.y)+.79*packet);
	float taper=.10+.24*smoothstep(-.64,.72,packet);
	float broken=smoothstep(-.5,.57,packet)*smoothstep(-.7,.50,sin(p.x*.51+p.y*.27+ocean_time*.19));
	float streak=(1.-smoothstep(taper*.20,taper+.10,abs(folded)))*broken;
	float broad=(.5+.5*crosswave)*(.5+.5*stroke);
	float lit_cuff=clamp(.38+.55*steep+.07*horizon,0.,1.);
	ink=mix(ink,jade.rgb,.19*broad*near_ripple);
	ink=mix(ink,mint.rgb,lit_cuff*(.12*broad+.63*streak)*near_ripple*(1.-.52*roof)*(1.-.62*free_lip));
	float ribbon=smoothstep(.10,.64,steep)*(1.-smoothstep(.65,.94,steep));
	ink=mix(ink,mint.rgb,ribbon*(.08+.07*crosswave)*(1.-.62*roof));
	vec2 where=(world_p.xz+vec2(32.,38.))/vec2(64.,40.);
	vec2 edge=min(where,1.-where)*vec2(textureSize(impact_foam,0));
	float impact=texture(impact_foam,where).r*clamp(min(edge.x,edge.y),0.,1.);
	float shore=smoothstep(.012,.047,depth)*(1.-smoothstep(.067,.20,depth));
	float shore_surge=smoothstep(.24,1.65,abs(beach_flow));
	float breaking=max(smoothstep(.012,.42,impact),smoothstep(.015,.39,aeration)*(1.-.78*roof));
	#ifdef V2_LIP
	// Entrainment travels along the curling lip. Keep the falling curtain
	// translucent in colour: broad white bands flatten the entire aperture.
	float fold=breaker_data.b;
	float wisps=.50+.24*sin(.37*world_p.x-.16*world_p.z+ocean_time*.48)
		+.16*sin(.77*world_p.x+.13*world_p.y-ocean_time*.29)+.10*crosswave;
	// Light crosses a short path at the free edge and a longer path through
	// the heavy fold. Use real sheet thickness and viewing angle, not a stripe.
	float path_m=max(0.,hydro_length)/max(.25,eye);
	float transmitted=exp(-1.6*path_m);
	float skylight=clamp(.53+.47*normal.y,0.,1.);
	vec3 deep_fold=mix(abyss.rgb,blue.rgb,.17+.43*skylight);
	vec3 edge_light=mix(jade.rgb,mist.rgb,.12+.48*skylight);
	vec3 lit_sheet=mix(deep_fold,edge_light,transmitted);
	ink=mix(ink,lit_sheet,free_lip*(.55+.28*smoothstep(.15,.83,fold)));
	float fine_edge=smoothstep(.86+.055*wisps,1.,fold);
	float film=smoothstep(.03,.63,aeration)*free_lip;
	float mist_edge=film*(.06+.55*fine_edge)*(.57+.43*wisps);
	ink=mix(ink,mix(jade.rgb,mist.rgb,.43+.28*light),mist_edge);
	float knot=smoothstep(.49,.84,wisps)*smoothstep(.96,1.,fold);
	ink=mix(ink,spume.rgb,film*(.06*fine_edge+.36*knot));
#else
	float fillet=clamp(breaking*.83+tip*.60+shore*(.59+.34*shore_surge),0.,1.);
	// Broken whitewater riding the top of every standing crest.
	float ragged=.5+.3*sin(.71*world_p.x+.23*world_p.z+ocean_time*.9)+.2*sin(.29*world_p.x-ocean_time*.6);
	float high=world_p.y+(ragged-.5)*1.4;
	float cap=whitecaps*smoothstep(3.3,4.4,high)*(1.-smoothstep(.07,.22,steep))
		*smoothstep(.45,.85,ragged)*(1.-smoothstep(70.,190.,length(INV_VIEW_MATRIX[3].xyz-world_p)));
	fillet=clamp(fillet+cap*.72,0.,1.);
	float cut=.05*stroke+.055*crosswave;
	ink=mix(ink,mist.rgb,smoothstep(.15,.55,fillet+cut)*.83);
	ink=mix(ink,spume.rgb,smoothstep(.46,.79,fillet+cut));
#endif
	ALBEDO=ink;
#ifdef V2_SHOAL
	float w=mapped_hydro?smoothstep(-6.,-2.5,world_p.z):1.;
	ALPHA=mix(1.,mix(.19,1.,max(smoothstep(.012,.76,depth),smoothstep(.26,.7,fillet))),w);
#endif
}
