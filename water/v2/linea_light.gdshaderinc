// Large-scale optics change over metres, not individual pixels. Evaluate
// these on the actual displaced faces; the fragment still handles capillaries,
// subpixel edge filtering, glints and foam where the surface breaks.
vec3 toward_eye=normalize(INV_VIEW_MATRIX[3].xyz-world_p);
float column=max(0.,hydro_length);
float detached=0.;
float covered=roof_contact;
#ifdef V2_LIP
	detached=sheet_contact?sea_detached_film(sheet_distances.x,hydro_length,beach_flow):1.;
	column=mix(max(0.,sheet_distances.y),3.,detached);
	covered=detached*(1.-breaker_data.a);
#endif
float shallow=1.-smoothstep(.15,5.8,column);
float facing=dot(face_normal,LINEA_SUN);
float shoulder=smoothstep(.35,4.2,world_p.y);
float slope=smoothstep(.08,.58,length(face_normal.xz));
float through=smoothstep(-.23,.89,-dot(toward_eye,LINEA_SUN));
float sunward=shoulder*(.50+.50*slope)*(.48+.52*through);
vec3 body=mix(abyss.rgb,blue.rgb,.29+.57*smoothstep(-.65,.42,facing));
body=mix(body,jade.rgb,.56*shallow+.28*smoothstep(-.05,.78,facing));
body=mix(body,abyss.rgb,.36*slope*(1.-shoulder));
body=mix(body,mint.rgb,.34*shallow*shallow);
// The crest transmits turquoise even when its sunward side faces away.
vec3 crest_tint=mix(jade.rgb,mint.rgb,.12+.17*through);
body=mix(body,crest_tint,.91*sunward);
body=mix(body,abyss.rgb,.53*covered);
#ifdef V2_LIP
	// A thin moving air-backed sheet: distinguish the heavy folded heel,
	// milky sunlit rim and shadowed cavity by width, orientation and fold.
	float path=max(0.,hydro_length)/max(.18,abs(dot(toward_eye,face_normal)));
	float thin=1./(1.+4.8*path);
	float folded=clamp(breaker_data.b,0.,1.);
	float scatter=thin*(.32+.41*folded+.27*through);
	vec3 under=mix(abyss.rgb,blue.rgb,.14+.33*(.5+.5*face_normal.y));
	vec3 rim=mix(jade.rgb,mint.rgb,.14+.45*through);
	body=mix(body,mix(under,rim,scatter),detached*.80);
	sunward=max(sunward,detached*thin*(.37+.63*folded));
#endif
body_ink=vec4(body,sunward);
float horizon_fade=1.-smoothstep(70.,190.,length(INV_VIEW_MATRIX[3].xyz-world_p));
float flat_crest=1.-smoothstep(.07,.22,1.-clamp(face_normal.y,0.,1.));
water_light=vec4(column,detached,covered,whitecaps*shoulder*flat_crest*horizon_fade);
