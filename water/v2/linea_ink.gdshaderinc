// Surface, shoal and plunging lip share one wind field and light palette.
void fragment() {
	float depth=water_light.x;
	float free_lip=water_light.y;
	float roof=water_light.z;
#ifndef V2_LIP
	if(hydro_length>=0. && depth<.008){discard;}
#endif
	vec3 view=normalize(INV_VIEW_MATRIX[3].xyz-world_p);
	vec3 n=normalize(face_normal);
	vec2 p=world_p.xz+world_p.y*vec2(.17,-.53);
	// The existing tile contains directional slopes, transported foam and air
	// pockets. A single filtered lookup supplies all of them at the right LOD.
	float drift=sin(dot(p,vec2(.11,.14))+ocean_time*.24);
	vec2 atlas_uv=(p+vec2(.65*drift+.24*ocean_time,.34*drift-.15*ocean_time))*vec2(.092,.074);
#ifdef V2_LIP
	// Unfold the vertical jet into its own flowing coordinates. Do not
	// project a whole vertical face onto one horizontal texel.
	atlas_uv=vec2(.102*world_p.x+.014*world_p.z,.044*world_p.y-.039*world_p.z)+vec2(.035*drift,-.019*ocean_time);
#endif
	vec4 sea=texture(grain_atlas,atlas_uv);
	vec2 grad=2.*sea.rg-1.;
	float detail=1.-smoothstep(.25,1.35,length(fwidth(p)));
	vec3 normal=normalize(n+detail*vec3(.17*grad.x,0.,.20*grad.y));
	vec3 ink=body_ink.rgb;
	float sun_dot=dot(reflect(-view,normal),LINEA_SUN);
	float sky=1.-smoothstep(.04,.64,abs(dot(view,normal)));
	ink=mix(ink,mist.rgb,.39*sky*(1.-.77*roof));
	float glint=smoothstep(.981,.999,sun_dot)*(.22+.39*sea.r*detail);
	ink=mix(ink,honey.rgb,(.105*smoothstep(.95,.996,sun_dot)+glint)*(1.-.82*roof));
	// Intermittent high-value threads travel THROUGH the thinning curtain.
	// Keep them after sheet extinction and below foam: a wet, fibrous wall
	// instead of a uniform navy roof. The lower face remains much darker.
	float fibres=clamp(.65*sea.r+.35*sea.a,0.,1.);
	float eddy=clamp(.44+.25*grad.y+.18*grad.x+.13*drift,0.,1.);
	float veil=smoothstep(.48,.83,fibres)*smoothstep(.20,.78,sea.a);
	ink=mix(ink,mint.rgb,detail*(.19*smoothstep(.53,.87,eddy)+(.10+.58*veil)*body_ink.a));

	// Both meshes sample the same deposited impact and shoal colours. No
	// painted seam at touchdown. Foam winds around openings rather than erasing
	// the underlying gradient with one solid white strip.
	vec2 uv=(world_p.xz+vec2(32.,38.))/vec2(64.,40.);
	vec2 edge=min(uv,1.-uv)*vec2(textureSize(impact_foam,0));
	float inside=clamp(min(edge.x,edge.y),0.,1.);
	float impact=0.;
	if (inside>0.) {impact=texture(impact_foam,uv).r*inside;}
	float surge=smoothstep(.24,1.65,abs(beach_flow));
	float strand=depth+(.035*drift+.025*grad.y)*detail;
	float lace=smoothstep(.008,.045,depth)*(1.-smoothstep(.048,.22,strand));
	float foam=max(smoothstep(.015,.40,impact),smoothstep(.014,.40,breaker_data.r)*(1.-.78*roof));
	float ragged=.39*sea.a+.32*sea.r+.29*(.5+.5*drift);
	float cap=water_light.w*smoothstep(.29,.76,ragged);
	foam=clamp(.83*foam+lace*(.57+.32*surge)+.79*cap+.29*body_ink.a*veil*whitecaps,0.,1.);
#ifdef V2_LIP
	// Bubbles entrained by the breaker become wispy bright edges, not a
	// single opaque white strip. They taper and merge on touchdown.
	float edge_air=smoothstep(.64,.99,breaker_data.b)*smoothstep(.014,.42,breaker_data.r);
	float tattered=clamp(.18+.86*sea.b+.26*sea.a,0.,1.);
	foam=mix(foam,edge_air*tattered,free_lip);
#endif
	float openings=(.58*eddy+.42*sea.b-.46)*detail;
	ink=mix(ink,mist.rgb,.81*smoothstep(.10,.51,foam+.23*openings));
	ink=mix(ink,spume.rgb,smoothstep(.46,.79,foam+.45*openings));
#ifndef V2_LIP
	// Only the water touching a wetted board receives these marks. A steep
	// passing face or distant tube can't acquire the board's silhouette.
	if (abs(hull_point.y)<.29 && hull_point.z> -1.17 && hull_point.z < 2.85 && abs(hull_point.x)<.93) {
		vec2 ellipse=hull_point.xz*vec2(2.42,.89);
		float r2=dot(ellipse,ellipse);
		float contact=1.-smoothstep(.055,.22,abs(hull_point.y));
		ink=mix(ink,abyss.rgb,.57*contact*(1.-smoothstep(.43,1.08,r2)));
		// Show water separating at the rails until the shed foam takes over.
		// This is limited to the tail's immediate, still-wet surface, not a
		// long V glued to the board that swings sideways when the player turns.
		float aft=hull_point.z;
		float beam=.22+.20*max(0.,aft);
		float edge_lace=abs(abs(hull_point.x)-beam);
		float rail=(1.-smoothstep(.018,.075+.10*max(0.,aft),edge_lace))
			*smoothstep(-.43,.57,aft)*(1.-smoothstep(.95,2.85,aft));
		ink=mix(ink,spume.rgb,rail*rail_wash*(.53+.47*sea.b)*(1.-smoothstep(.10,.29,abs(hull_point.y))));
	}
#endif
	ALBEDO=ink;
#ifdef V2_SHOAL
	float w=mapped_hydro?smoothstep(-6.,-2.5,world_p.z):1.;
	ALPHA=mix(1.,mix(.19,1.,max(smoothstep(.012,.76,depth),smoothstep(.26,.7,foam))),w);
#endif
}
