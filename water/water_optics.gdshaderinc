// The same optics for the curling sheet, opaque sea, and translucent tideline.
// No analytic wave function here: the visual macro shape comes exclusively
// from the shared CPU field texture or, for the lip, its authored geometry.
uniform bool sample_grid = false;
uniform sampler2D height_frames : repeat_disable, filter_nearest;
uniform sampler2D roof_columns : repeat_disable, filter_nearest;
// R/G = CC0 tileable normal slopes; B/A = the original whitewater lace and cover.
uniform sampler2D pattern_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_panorama : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 cell_texel;
uniform float ocean_time;
uniform float frame_blend;
uniform vec4 wake_points[7];
uniform vec2 wake_center;
uniform vec4 impact_stamp = vec4(0.0,0.0,-1000.0,0.0);
uniform vec4 abyss : source_color = vec4(0.041, 0.168, 0.250, 1.0);
uniform vec4 offshore : source_color = vec4(0.066, 0.267, 0.321, 1.0);
uniform vec4 reef : source_color = vec4(0.101, 0.411, 0.393, 1.0);
uniform vec4 jade : source_color = vec4(0.29, 0.568, 0.490, 1.0);
uniform vec4 lace_color : source_color = vec4(0.855, 0.915, 0.851, 1.0);
uniform vec4 sky_zenith : source_color = vec4(0.235, 0.465, 0.565, 1.0);
uniform vec4 sky_edge : source_color = vec4(0.726, 0.789, 0.750, 1.0);
uniform vec4 sun_glow : source_color = vec4(1.0, 0.855, 0.640, 1.0);
uniform vec3 sun_vector = vec3(-0.47, 0.24, -0.85);

varying vec3 world_p;
varying vec3 macro_n;
varying vec3 break_data;
varying float sheet_side;
varying float roof_shade;

float field_value(vec2 tex_at) {
	vec2 heights = textureLod(height_frames, tex_at, 0.0).rg;
	return mix(heights.x, heights.y, frame_blend);
}

void vertex() {
	break_data = COLOR.rgb;
	sheet_side = COLOR.a;
	roof_shade = 0.;
	if (sample_grid) {
		vec4 local_field = textureLod(height_frames, UV, 0.0);
		VERTEX.y = mix(local_field.r, local_field.g, frame_blend);
		float hx = (field_value(UV + vec2(cell_texel.x, 0.0)) - field_value(UV - vec2(cell_texel.x, 0.0))) * UV2.x;
		float hz = (field_value(UV + vec2(0.0, cell_texel.y)) - field_value(UV - vec2(0.0, cell_texel.y))) * UV2.y;
		NORMAL = normalize(vec3(-hx, 1.0, -hz));
		break_data = vec3(mix(local_field.b,local_field.a,frame_blend),0.,0.);
		vec3 current_roof=textureLod(roof_columns,vec2(UV.x,.25),0.).rgb;
		vec3 next_roof=textureLod(roof_columns,vec2(UV.x,.75),0.).rgb;
		vec3 roof=mix(current_roof,next_roof,abs(next_roof.x-current_roof.x)<16.?frame_blend:step(.5,frame_blend));
		float z=(MODEL_MATRIX*vec4(VERTEX,1.)).z;
		float lane=(z-roof.x)/max(.01,roof.y);
		roof_shade=roof.z*smoothstep(-.36,.17,lane)*(1.-smoothstep(.88,1.52,lane));
	}
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	macro_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float rider_foam(vec2 p) {
	// All taps are culled for the vast majority of the sea. Each short real
	// trajectory segment expands into a pair of trails where the rails have cut.
	vec2 dc = p-wake_center;
	float amount = 0.0;
	if (dot(dc,dc) < 225.0) {
		for (int i=0; i<7; i++) {
			vec4 a=wake_points[i];
			vec4 b=wake_points[(i+1)%7];
			float dt=b.z-a.z;
			vec2 d=b.xy-a.xy;
			float len2=dot(d,d);
			if (dt>0.0 && dt<0.7 && len2>0.04 && len2<36.0 && b.w>0.0) {
				float along=clamp(dot(p-a.xy,d)/len2,0.0,1.0);
				float age=ocean_time-mix(a.z,b.z,along);
				float life=1.0-smoothstep(0.12,1.6,age);
				float lateral=length(p-(a.xy+along*d));
				float breadth=0.16+age*0.57;
				float rail=1.0-smoothstep(0.035,0.21+age*0.18,abs(lateral-breadth));
				float wash=0.27*(1.0-smoothstep(0.0,breadth,lateral));
				amount=max(amount,(wash+rail)*life*mix(a.w,b.w,along));
			}
		}
	}
	return amount;
}

void fragment() {
	vec3 eye_delta = INV_VIEW_MATRIX[3].xyz-world_p;
	float eye_range=length(eye_delta);
	vec3 eye=eye_delta/max(eye_range,0.001);
	vec3 gn=normalize(macro_n);
	bool underside=dot(gn,eye)<0.0;
	if (underside) { gn=-gn; }
	vec3 tx=normalize(vec3(1.,0.,0.)-gn*gn.x);
	vec3 tz=normalize(cross(tx,gn));
	// Unfold q monotonically over the returning lip: simply projecting x/z
	// makes foam stretch into broad stripes on a nearly vertical sheet.
	float face_projection=sample_grid?(-.42*world_p.y*gn.z):(.12*world_p.y+break_data.b*8.1);
	vec2 coordinates=world_p.xz+vec2(0.,face_projection);
	// Two drift directions with different wavelengths; only the NORMAL is
	// perturbed. World coordinates anchor foam when the LOD patch moves.
	float phase=ocean_time;
	vec2 advect=vec2(phase*0.023,phase*0.049);
	vec4 long_ripples=texture(pattern_tex,coordinates*vec2(.143,.174)-advect*.43);
	mat2 wind_turn=mat2(vec2(.842,.539),vec2(-.539,.842));
	vec2 turned=wind_turn*coordinates;
	vec4 short_ripples=texture(pattern_tex,turned*vec2(.385,.55)+vec2(.12,-.32)+advect*.55);
	float detail=1.0-smoothstep(25.0,150.0,eye_range);
	// Rotate the shorter sampled slope back into the wave's tangent frame.
	vec2 slopes=(long_ripples.rg-.5)*vec2(.46,.51)+transpose(wind_turn)*((short_ripples.rg-.5)*vec2(.27,.33))*detail;
	slopes*=1.0-.33*clamp(break_data.r,0.,1.);
	vec3 normal=normalize(gn+tx*slopes.x+tz*slopes.y);
	NORMAL=normalize((VIEW_MATRIX*vec4(normal,0.)).xyz);

	// True sand profile from the coast: deep water never uses scene depth,
	// screen copies, alpha sorting, or a full-screen refractive pass.
	float bed=world_p.z<0.0?world_p.z*0.29:world_p.z*0.07;
	float column=max(0.0,world_p.y-bed);
	vec3 water=mix(abyss.rgb,offshore.rgb,1.0-smoothstep(7.,38.,column));
	water=mix(water,reef.rgb,(1.0-smoothstep(2.,11.,column))*.87);
	water=mix(water,jade.rgb,(1.0-smoothstep(0.,3.7,column))*.63);
	float face=1.0-clamp(gn.y,0.,1.);
	float sheet=break_data.g;
	vec3 sun=normalize(sun_vector);
	float transmission=(0.24+0.76*max(dot(-sun,gn),0.0))*smoothstep(.4,2.4,world_p.y);
	vec3 glass=reef.rgb*vec3(.76,1.24,1.11);
	water=mix(water,glass,clamp(transmission*.48+face*.24+sheet*.18,0.0,.74));
	bool inner_sheet=!sample_grid && sheet_side<.60;
	if (sheet>.045) {
		// Thick base, transmitted jade crown and a slightly luminous thin lip.
		// q is the physical arc parameter, not a screen-space stripe.
		float q=clamp(break_data.b,0.,1.);
		float crown=clamp(.24+.54*max(gn.y,0.)+.20*transmission,0.,1.);
		vec3 rolled=mix(abyss.rgb*vec3(.78,.93,.99),reef.rgb*vec3(.91,1.18,1.08),crown);
		float thin=smoothstep(.55,.91,q)*(1.-smoothstep(.91,1.,q))*(.5+.5*long_ripples.a);
		water=mix(water,mix(rolled,jade.rgb,thin*.35),sheet*.63);
	}
	if (underside || inner_sheet) {
		// The underside of this thick geometric curl has its own normals; do
		// not flip the correct wall normal just because its material is darker.
		water=mix(water,abyss.rgb*.64,.30+sheet*.32);
	}
	float nv=clamp(dot(normal,eye),0.0,1.0);
	float grazing=1.0-nv;
	float grazing2=grazing*grazing;
	float fresnel=.0204+.9796*grazing2*grazing2*grazing;
	vec3 reflection=reflect(-eye,normal);
	// Same equiangular sky lookup as the level. Clamp reflected elevations
	// at the marine horizon so the lower atlas hemisphere cannot paint the sea.
	float sky_up=clamp(reflection.y,.006,.99997);
	vec2 reflect_uv=vec2(.5+atan(reflection.x,-reflection.z)/TAU,.5-asin(sky_up)/PI);
	float mip=3.45+2.10*(1.-detail)+1.55*break_data.r;
	vec3 sky=mix(sky_edge.rgb,sky_zenith.rgb,sqrt(sky_up));
	sky=mix(sky,textureLod(sky_panorama,reflect_uv,mip).rgb,.76);
	float sun_alignment=max(0.0,dot(reflection,sun));
	// Bounded solar glitter keeps the golden path without a blown-out white
	// disk on the grazing shoal (very low roughness GGX clips in Web's LDR).
	float gold=pow(sun_alignment,28.)*.22+pow(sun_alignment,155.)*.72;
	sky=mix(sky,sun_glow.rgb,min(gold,.95));
	// Looking into another swell below the horizon is not a view of sky.
	// Inside the curling wall, water and occlusion replace most of that view.
	float open_sky=mix(.40,.86,smoothstep(-.075,.11,reflection.y));
	float shelter=max(roof_shade,inner_sheet?.82:0.0);
	water=mix(water,sky,fresnel*open_sky*(1.-.57*shelter));

	// Broken-cell foam. Current lip masks and older physical crest footprints
	// produce dense aeration, irregular rafts, stretched lacelike veins and spray.
	vec2 curl_uv=coordinates*vec2(.088,.185)-vec2(.015,.062)*phase
		+(long_ripples.rg-.5)*vec2(.115,.17);
	vec4 cell=texture(pattern_tex,curl_uv);
	float film=break_data.r*(1.-.52*roof_shade);
	// The zenith of the curled arc is near q=.2, before the free lip. Short
	// patches of aerated water there outline the real bend without drawing a
	// white stripe along every wave or depending on screen-space edges.
	if (!sample_grid) {
		float crest_arc=1.-smoothstep(.026,.16,abs(break_data.b-.205));
		float tassels=smoothstep(.30,.73,cell.a+.13*(long_ripples.a-.5));
		film=max(film,crest_arc*sheet*(.10+.59*tassels));
	}
	float wash_gap=.24*(cell.a-.5)+.36*(long_ripples.g-.5);
	float shore=1.0-smoothstep(.065+wash_gap,.63+.30*cell.a+wash_gap,column);
	float wake=rider_foam(world_p.xz);
	float impact_age=phase-impact_stamp.z;
	if (impact_age>=0.0 && impact_age<1.38 && impact_stamp.w>.01) {
		float r=length(world_p.xz-impact_stamp.xy);
		float pulse=1.-smoothstep(.035,.22+impact_age*.13,abs(r-(.19+impact_age*1.35)));
		wake=max(wake,pulse*(1.-smoothstep(.12,1.38,impact_age))*impact_stamp.w);
	}
	float source=max(max(film,wake*.94),shore*.85);
	float lace=max(cell.b*(.66+.34*short_ripples.b),short_ripples.b*.55);
	// Looking up through a projected whitecap is not the same as seeing its
	// top. Light diffuses through that water; do not paint sharp cell outlines
	// on the tunnel ceiling or in its contact shadow.
	float immersed_foam=max(roof_shade,inner_sheet?1.:0.);
	float soft_cells=smoothstep(.21,.76,.55*cell.a+.39*short_ripples.a+.06*short_ripples.b);
	lace=mix(lace,soft_cells,.78*immersed_foam);
	float islands=smoothstep(.16,.84,cell.a);
	// Density ramps continuously instead of thresholding a scrolling sheet.
	// At low source only thin separated threads survive; the core stays aerated.
	float body=smoothstep(.12,.85,source)*(.12+.31*lace+.20*islands);
	float threads=smoothstep(.15,.80,source)*smoothstep(.22,.76,lace)*(.54+.17*islands);
	float white=clamp(body+threads,0.,.9)*(1.-.39*immersed_foam);
	float lather=clamp(source*(.075+islands*.095),0.,.18);
	vec3 foam=mix(lace_color.rgb*vec3(.74,.82,.83),lace_color.rgb,.36+.56*islands);
	water=mix(water,foam,lather);
	// The half-vector glint breaks into small, narrow golden ripples. Reserve
	// headroom by replacing body energy first instead of stacking highlights.
	vec3 h=normalize(eye+sun);
	float nh=max(dot(normal,h),0.0);
	float glitter=(.18*pow(nh,32.)+.84*pow(nh,174.))*(.74+.26*long_ripples.a)*(1.-white);
	if (underside || inner_sheet) { glitter*=.17; }
	glitter*=1.-.79*shelter;
	water=mix(water,abyss.rgb*.82,roof_shade*.30);
	ALBEDO=mix(water,foam,white)*(1.-.56*glitter)*(1.-.14*shelter);
	ROUGHNESS=mix(.36+.055*(1.-detail),.68,white);
	METALLIC=0.;
	SPECULAR=0.;
	// Green bounces through the thin upper wall even when its visible face
	// looks away from the sun. Keep the trough absorptive so its curvature reads.
	float top_light=smoothstep(.62,2.65,world_p.y)*(.24+.76*max(dot(-sun,gn),0.))
		*(.31+.69*face)*(inner_sheet?.43:1.0)*(1.-white);
	EMISSION=vec3(.039,.20,.153)*top_light+sky*fresnel*.075+sun_glow.rgb*gold*(.115+.22*fresnel)*(1.0-white)
		+glass*transmission*.065+foam*white*.045
		+vec3(1.,.79,.50)*glitter*.79;
	EMISSION*=1.-shelter*.54;

#ifdef CURL_RIM
	// The free tip sits in front of the wave face. Let light through only its thin
	// last arc; depth prepass keeps the opaque remainder occluding the terrain.
	// Cap its projected width so a grazing view never makes the whole sheet clear.
	float rim_span=clamp(7.5*fwidth(break_data.b),.000085,.135);
	float rim=1.-smoothstep(0.,rim_span,1.-break_data.b);
	ALPHA=1.-rim*(.76+.145*long_ripples.a)*(1.-.20*white);
#endif

#ifdef TRANSLUCENT_SHOAL
	// Only the shoal is in the transparent queue. Real seabed and submerged
	// objects are visible through it; foam remains nearly opaque.
	if (world_p.y < bed-.045) { discard; }
	float low=1.0-smoothstep(.1,2.6,column);
	float caustic=(1.0-smoothstep(.018,.19,abs(cell.b-.62)))*smoothstep(.15,.55,short_ripples.a)*low;
	EMISSION+=jade.rgb*caustic*.032*(1.-white);
	float attenuation=1.0-exp(-column*.83);
	ALPHA=mix(clamp(.12+.88*attenuation+fresnel*.73,0.,1.),1.,clamp(white+shore*.105,0.,1.));
#endif
}
