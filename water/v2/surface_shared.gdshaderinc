#include "res://water/v2/optics.gdshaderinc"

// This optional wrapper is only used for optical comparison with the frozen
// pre-v2 scene. None of the live CPU material variants declares these samplers.
#ifdef V2_LEGACY_GRID
uniform sampler2D height_frames : repeat_disable, filter_nearest;
uniform sampler2D roof_columns : repeat_disable, filter_nearest;
uniform vec2 cell_texel;
uniform float frame_blend;
#else
uniform bool vertex_hydro = true;
#ifndef V2_LIP
uniform bool mapped_hydro = false;
uniform sampler2D hydro_map : repeat_disable, filter_nearest;
uniform vec2 hydro_texel;
uniform vec2 hydro_height_range; // (minimum, span) in metres, shared with the CPU encoder.
#endif
#endif
uniform sampler2D coast_sky : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D impact_foam : hint_default_black, repeat_disable, filter_linear;
uniform sampler2D grain_atlas : repeat_enable, filter_linear_mipmap;
uniform float ocean_time;
uniform float fresnel_ior = 1.333;
uniform vec3 absorption_rgb = vec3(.55,.21,.115);
uniform vec2 coast_slope = vec2(.29,.07);
uniform vec3 sun_vector = vec3(-.47,.24,-.85);
uniform vec4 sun_tint : source_color = vec4(1.,.823,.602,1.);
uniform vec4 cloud_horizon : source_color = vec4(.689,.757,.769,1.);
uniform vec4 upper_sky : source_color = vec4(.232,.442,.581,1.);
uniform vec4 seawater : source_color = vec4(.077,.345,.355,1.);
uniform vec4 deep_water : source_color = vec4(.035,.170,.222,1.);
uniform vec4 spray_white : source_color = vec4(.765,.838,.805,1.);
uniform vec4 bottom_reference : source_color = vec4(.484,.442,.347,1.);

#ifdef V2_LIP
uniform bool sheet_contact = false;
varying vec2 sheet_distances;
#endif

#ifdef V2_LINEA
uniform vec4 abyss : source_color=vec4(.038,.177,.30,1.);
uniform vec4 blue : source_color=vec4(.065,.359,.50,1.);
uniform vec4 jade : source_color=vec4(.105,.620,.63,1.);
uniform vec4 mint : source_color=vec4(.48,.82,.71,1.);
uniform vec4 mist : source_color=vec4(.67,.827,.82,1.);
uniform vec4 spume : source_color=vec4(.947,.969,.874,1.);
uniform vec4 honey : source_color=vec4(1.,.865,.61,1.);
uniform float whitecaps=0.;

const vec3 LINEA_SUN=vec3(-.250158,.277411,-.927610);
varying vec4 body_ink; // RGB optical colour; A sunlit shoulder
varying vec4 water_light; // depth, detached film, roof, whitecap
#ifndef V2_LIP
// Transform the real surface into board space at the vertices, not per pixel.
uniform mat4 hull_from_world;
uniform float rail_wash = 0.;
varying vec3 hull_point;
#endif
#endif
varying vec3 world_p;
varying vec3 face_normal;
varying vec4 breaker_data;
varying float roof_contact;
varying float hydro_length;
varying float beach_flow;

#ifdef V2_LEGACY_GRID
float displayed_height(vec2 at_uv) {
	vec2 step_pair=textureLod(height_frames,at_uv,0.0).rg;
	return mix(step_pair.x,step_pair.y,frame_blend);
}
#endif

#ifndef V2_LIP
#ifndef V2_LEGACY_GRID
// A byte atlas (not color) transports exact quantized state from HydroCore.
// The GPU does not advance, smooth or synthesize the water field.
vec2 hydro_point(vec2 cell) {
	vec4 packed_state=textureLod(hydro_map,cell,0.);
	vec2 scales=vec2(65280.,255.);
	vec2 code=vec2(dot(packed_state.rg,scales),dot(packed_state.ba,scales))*(1./65535.);
	return vec2(hydro_height_range.x + hydro_height_range.y * code.x, 96. * code.y);
}

float hydro_gradient(float prev,float here,float next,vec2 span) {
	if (span.x<.0001) {return span.y<.0001 ? 0.0 : (next-here)/span.y;}
	if (span.y<.0001) {return (here-prev)/span.x;}
	// Quadratic central slope on a non-uniform lattice avoids a band at the
	// change of mesh density. At the edges the slope is one-sided.
	vec2 delta=vec2(here-prev,next-here)/span;
	return dot(delta,span.yx)/(span.x+span.y);
}
#endif
#endif

void vertex() {
	breaker_data=COLOR;
	roof_contact=0.0;
	hydro_length=-1.0;
	beach_flow=0.0;
#ifdef V2_LEGACY_GRID
	{
		vec4 wave=textureLod(height_frames,UV,0.);
		vec2 cx=vec2(cell_texel.x,0.);
		vec2 cz=vec2(0.,cell_texel.y);
		VERTEX.y=mix(wave.r,wave.g,frame_blend);
		float dx=(displayed_height(UV+cx)-displayed_height(UV-cx))*UV2.x;
		float dz=(displayed_height(UV+cz)-displayed_height(UV-cz))*UV2.y;
		NORMAL=normalize(vec3(-dx,1.,-dz));
		breaker_data=vec4(mix(wave.b,wave.a,frame_blend),0.,0.,1.);
		// Local aperture under a roof already in world space. Discontinuous
		// switches between distant sets must never interpolate between reefs.
		vec3 o=textureLod(roof_columns,vec2(UV.x,.25),0.).rgb;
		vec3 n=textureLod(roof_columns,vec2(UV.x,.75),0.).rgb;
		float swap=abs(o.x-n.x)>14.0?step(.5,frame_blend):frame_blend;
		vec3 section=mix(o,n,swap);
		float rz=((MODEL_MATRIX*vec4(VERTEX,1.)).z-section.x)/max(.04,section.y);
		roof_contact=section.z*smoothstep(-.28,.34,rz)*(1.-smoothstep(.82,1.45,rz));
	}
#else
#ifdef V2_LIP
	hydro_length=vertex_hydro ? UV2.x : -1.0;
	beach_flow=UV2.y;
	sheet_distances=UV;
#else
	if (mapped_hydro) {
		vec2 sample_data=hydro_point(UV);
		vec2 cx=vec2(hydro_texel.x,0.);
		vec2 cz=vec2(0.,hydro_texel.y);
		vec2 hx0=hydro_point(UV-cx);
		vec2 hx1=hydro_point(UV+cx);
		vec2 hz0=hydro_point(UV-cz);
		vec2 hz1=hydro_point(UV+cz);
		VERTEX.y=sample_data.x;
		hydro_length=sample_data.y;
		vec4 spacing=CUSTOM0*step(vec4(.008),vec4(hx0.y,hx1.y,hz0.y,hz1.y));
		float dx=hydro_gradient(hx0.x,sample_data.x,hx1.x,spacing.xy);
		float dz=hydro_gradient(hz0.x,sample_data.x,hz1.x,spacing.zw);
		NORMAL=normalize(vec3(-dx,1.,-dz));
		roof_contact=breaker_data.g;
		beach_flow=UV2.y;
	} else if (vertex_hydro) {
		hydro_length=max(0.0,UV2.x);
		roof_contact=breaker_data.g;
		beach_flow=UV2.y;
	}
#endif
#endif
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	face_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
#ifdef V2_LINEA
#ifndef V2_LIP
	hull_point=(hull_from_world*vec4(world_p,1.)).xyz;
#endif
	#include "res://water/v2/linea_light.gdshaderinc"
#endif
}

#ifdef V2_LINEA
#include "res://water/v2/linea_ink.gdshaderinc"
#else
vec3 coast_radiance(vec3 direction,float rough_mip) {
	vec2 latlon=vec2(.5+atan(direction.x,-direction.z+.00001)/(2.*PI),acos(clamp(direction.y,0.,1.))/PI);
	return textureLod(coast_sky,latlon,rough_mip).rgb;
}

uniform bool pixel_art = false;

void fragment() {
	vec3 vdelta=INV_VIEW_MATRIX[3].xyz-world_p;
	float range_to_eye=max(.001,length(vdelta));
	vec3 view=vdelta/range_to_eye;
	vec3 basis_n=normalize(face_normal);
	bool back=dot(basis_n,view)<0.0;
	if (back) {basis_n=-basis_n;}
	float grain_foam=clamp(breaker_data.r,0.,1.);
	float optical_flow=beach_flow;
#ifdef V2_LIP
	float q=clamp(breaker_data.b,0.,1.);
	float jet_air=grain_foam;
	float sheet=clamp(breaker_data.g,0.,1.);
	// With the signed interface, zero is a measured, fully squeezed film.
	// Only the negative no-data sentinel may use the older heuristic.
	bool has_measured_width=sheet_contact ? hydro_length>=0.0 : hydro_length>.001;
	float wall_width=has_measured_width ? hydro_length : mix(.44,.07,smoothstep(.18,.95,q));
	float free_film=1.0;
	if (sheet_contact) {
		free_film=sea_detached_film(sheet_distances.x,wall_width,beach_flow);
		// Near touchdown the offset vertices already follow the receiving surface.
		// Differentiating a projected fold per fragment gave every triangle a
		// different receiver normal; retain the continuous mesh normal here.
	}
	float enclosed=(1.0-smoothstep(.25,1.0,breaker_data.a))*free_film;
	// At contact, use the same flow texture/foam baseline as the bulk. The
	// real dissipation event alone deposits whitening into that bulk.
	grain_foam*=free_film;
	optical_flow*=free_film;
#else
	float enclosed=0.0;
	float seam=-.42*world_p.y*basis_n.z;
#endif
	vec3 tangent=normalize(vec3(1.,0.,0.)-basis_n*basis_n.x+vec3(0.,.00005,0.));
	vec3 across=normalize(cross(tangent,basis_n));

	// Capillary normals live entirely in the fragment. The roll parameter
	// unfolds the falling wall for foam; coordinates never reset at an LOD.
	#ifdef V2_LIP
	// A fixed oblique projection flows through the curled sheet between
	// triangles. The local normal rotates rapidly at the folded wet edge:
	// deriving UVs from it made texture lines turn at right angles.
	vec2 uv=vec2(world_p.x+.35*world_p.y,world_p.z*.54-.85*world_p.y);
#else
	vec2 uv=world_p.xz+vec2(.18*world_p.y*basis_n.x,seam);
#endif
	float flow=clamp(optical_flow,-4.,11.);
	float energy=clamp(grain_foam*.62+abs(flow)*.088,0.,1.);
	vec2 warp=vec2(sin(dot(uv,vec2(.83,.22))+ocean_time*.24),
		sin(dot(uv,vec2(-.28,.97))-ocean_time*.32));
	uv+=warp*(.26+.26*energy);
	// Bounded local advection/strain, layered on two continuous drifts.
	// No t*velocity shear spike when the authoritative field changes speed.
	float surge=flow*sin(dot(uv,vec2(.09,.24))-ocean_time*1.07)*.127;
	vec2 drift=vec2(.107,.226)*ocean_time+vec2(warp.x*surge*.20,surge);
	mat2 near_wind=mat2(vec2(.966,.259),vec2(-.259,.966));
	mat2 cross_wind=mat2(vec2(.766,-.643),vec2(.643,.766));
	vec4 tide=texture(grain_atlas,near_wind*(uv-drift)*vec2(.142,.153));
	vec4 flutter=texture(grain_atlas,cross_wind*(uv+drift*.53)*vec2(.41,.47)+vec2(.19,.35));
	float nearby=1.-smoothstep(20.,120.,range_to_eye);
	vec2 gradient=transpose(near_wind)*(tide.rg-.5)*vec2(.22,.31)+
		transpose(cross_wind)*(flutter.rg-.5)*vec2(.14,.18)*nearby;
	gradient*=mix(.82,1.31,energy)*(1.-.33*grain_foam);
	vec3 normal=normalize(basis_n+tangent*gradient.x+across*gradient.y);
	NORMAL=(VIEW_MATRIX*vec4(normal,0.)).xyz;

	float m=world_p.z<0.?coast_slope.x:coast_slope.y;
	float column=max(0.,world_p.y-world_p.z*m);
#ifdef V2_LIP
	if (sheet_contact) {column=max(0.,sheet_distances.y);}
#else
	if (hydro_length>=0.0) {column=hydro_length;}
#endif
	float nv=clamp(dot(view,normal),0.,1.);
	float f=sea_fresnel(nv,fresnel_ior);
	vec3 refracted=refract(-view,normal,1./fresnel_ior);
	float incidence=max(.33,-refracted.y+m*refracted.z);
	// A smooth layer over the beach and a much thinner optical path through a
	// falling crest are different uses of the same medium, not separate shaders.
	float waterpath=min(30.,column/incidence);
#ifdef V2_LIP
	float film_path=wall_width/max(.15,abs(dot(refracted,basis_n)));
	waterpath=mix(waterpath,film_path,free_film);
	column=mix(column,3.0,free_film);
#else
#ifndef V2_LEGACY_GRID
	if (hydro_length>=0.0 && column<.008) {discard;}
#endif
#endif
	vec3 t=sea_transmittance(absorption_rgb,waterpath);

	float ambient=sea_ambient_aperture(column,roof_contact,enclosed);
	vec3 sun=normalize(sun_vector);
	float dark=1.-ambient;
	// Directional single-scattering through the wet interval, shadowed underneath.
	// Approximate the inbound leg independently; there are no samples along a ray.
	float slope=1.-max(0.,basis_n.y);
	float sidelight=clamp(-dot(sun,basis_n),0.,1.);
	float lobe=sea_forward_lobe(dot(sun,-view));
	float wall_volume=smoothstep(.20,.65,slope)*smoothstep(-.95,2.4,world_p.y);
#ifdef V2_LIP
	wall_volume=mix(wall_volume,sheet*(.42+.58*smoothstep(.13,.75,q)),free_film);
#endif
	vec3 inbound=sea_transmittance(absorption_rgb,min(4.0,waterpath*.43));
	vec3 scatter=seawater.rgb*(.43+.55*ambient) +
		sun_tint.rgb*vec3(.075,.390,.267)*wall_volume*(.22+lobe*.78)*(.31+.69*sidelight)*inbound;
	// Sunlight reaching this sandy bottom is filtered twice: on its way
	// down the column, then on the way back to the eye. A thin wave face
	// should not turn into deep ocean colour as its optical path shrinks.
	vec3 seabed=bottom_reference.rgb*sea_transmittance(absorption_rgb,column/max(.30,sun.y));
#ifdef V2_LIP
	// A detached film is backed by open water or sky, not a shallow beach.
	seabed=mix(seabed,deep_water.rgb*.81,free_film);
#endif
	vec3 body=seabed*t+scatter*(1.-t);

	// Reflections are a continuous upper-hemisphere function; in the hollow
	// the view largely hits water, not sky. No render-target copies.
	vec3 r=reflect(-view,normal);
	float sky_height=sqrt(clamp(r.y,0.,1.));
	float sky_open=smoothstep(-.18,.12,r.y)*(1.-dark*.62);
	vec3 sky=mix(cloud_horizon.rgb,upper_sky.rgb,sky_height);
#ifndef V2_LEGACY_GRID
	// Same orientation and texture as coast/sky.gdshader. A roughened reflection
	// reads large cloud masses, not a second sun or noisy pin-sharp cloudlets.
	sky=coast_radiance(r,mix(4.0,5.5,energy));
#endif
	float sun_r=max(0.,dot(r,sun));
	float glint=.20*pow(sun_r,26.)+.64*pow(sun_r,100.);
	float sheen=f*(.58+.42*sky_open);
	// Incoming sky radiance is already lit; a diffuse sun on ALBEDO would
	// incorrectly darken the reflection on the back of a curling wave.
	body=mix(body,seawater.rgb*.48*(1.-sky_open),sheen*.73);
	float reflected=sky_open*sheen*.73;

	float coastal=smoothstep(.012,.13,column)*(1.0-smoothstep(.065+.09*tide.a,.61+.33*flutter.a,column));
	// Both receivers sample the same x/z footprint. Capillary detail can
	// vary with local advection without pulling this real impact onto a wall.
	vec2 footprint=(world_p.xz+vec2(32.,38.))/vec2(64.,40.);
	// A clamped R8 bank atlas has no water history outside its domain.
	// Keep bilinear samples continuous at its border without extending its
	// outermost foam parcel across the entire sea.
	vec2 edge=min(footprint,1.-footprint)*vec2(textureSize(impact_foam,0));
	float deposited=textureLod(impact_foam,footprint,0.).r*smoothstep(0.,1.,min(edge.x,edge.y));
	// Resolve coherent buoyant whitewater across the transported foam footprint;
	// its moving, partly translucent perimeter does not paint a solid ribbon.
	float bubble_cloud=smoothstep(.22,.74,.57*tide.a+.43*flutter.a);
	float rolling_foam=smoothstep(.04,.77,deposited)*(.23+.54*bubble_cloud+.15*flutter.b);
	float first=max(deposited,max(grain_foam*(1.-.49*roof_contact),coastal*.83));
#ifndef V2_LIP
	// Whitewater is gated by actual bathymetry, beachward current and slope.
	// There is no world-space flashing band on a still water column.
	float surf_aeration=smoothstep(.8,2.65,beach_flow)*smoothstep(.07,.55,column)*
		(1.-smoothstep(2.4,5.6,column))*(.32+.68*smoothstep(.04,.31,slope));
	first=max(first,surf_aeration);
#endif
	float continuity=clamp(tide.b*(.61+.39*flutter.b)+flutter.a*.25,0.,1.);
	float body_foam=smoothstep(.14,.86,first)*(.16+.50*continuity);
	float white=clamp(body_foam+smoothstep(.44,.86,first)*smoothstep(.23,.66,continuity)*.57,0.,.94);
#ifdef V2_LIP
	// A wet sheet can carry a little dissolved air, not the broad cell
	// boundaries of floating foam. Projecting those veins onto the steep
	// wall creates long chalk streaks; free foam now comes from its impacts.
	float aeration=smoothstep(.052,.51,grain_foam);
	float bubble_density=tide.a*.46+flutter.a*.39+length(gradient)*.15;
	float sparse_air=smoothstep(.35,.68,bubble_density);
	float thin_volume=smoothstep(0.0,.010,wall_width);
	// The air front sits on the overturning edge while its body stays clear.
	// Keep it attached to measured entrainment, not the height of every crest.
	float jet_fringe=smoothstep(.69,.97,q)*smoothstep(.06,.68,jet_air);
	float air_streak=smoothstep(.16,.76,.53*tide.a+.31*flutter.a+.38*tide.b);
	float sheet_air=max(aeration*(.08+.52*sparse_air)*thin_volume,jet_fringe*(.25+.60*air_streak));
	white=mix(max(white*.75,rolling_foam*.89),sheet_air,free_film);
#endif
	#ifndef V2_LIP
	white=max(white,rolling_foam);
#endif
	white*=1.-.18*max(enclosed,roof_contact);
	glint*=sky_open*(1.-white)*(.70+.30*smoothstep(.22,.64,tide.a*.63+flutter.a*.37));

#ifdef V2_SHOAL
	// Straight-alpha compositing still shows the real sand. The differential
	// extinction correction uses this beach's neutral sand as a local proxy;
	// it is exact at that color, and does not sample the pixels behind us.
#ifdef V2_LEGACY_GRID
	if (world_p.y<world_p.z*m-.045) {discard;}
#endif
	float average_t=dot(t,vec3(.22,.55,.23));
	float opacity=max(.065,1.-average_t*(1.-sheen));
	vec3 colored=(scatter*(1.-t)+bottom_reference.rgb*(t-vec3(average_t))*.73)/max(.10,1.-average_t);
	vec3 shoal_color=clamp(colored,vec3(.04),vec3(.89))*(1.-sheen*.78);
	float shoal_opacity=mix(opacity,1.,clamp(white+coastal*.085,0.,1.));
#ifdef V2_LEGACY_GRID
	float shore_weight=1.;
#else
	// The two strips share this row at z=-6. There is no step in either
	// colour, opacity or their first derivatives at that welded boundary.
	float shore_weight=mapped_hydro ? smoothstep(-6.,-2.5,world_p.z) : 1.;
#endif
	body=mix(body,shoal_color,shore_weight);
	reflected=mix(reflected,sheen*.78,shore_weight);
	ALPHA=mix(1.,shoal_opacity,shore_weight);
#endif

	if (pixel_art) {
		float tone=clamp(dot(body,vec3(.2126,.7152,.0722)),0.,1.);
		float band=floor(sqrt(tone)*8.+.5)/8.;
		vec3 teal=mix(vec3(.025,.12,.19),vec3(.24,.78,.70),band);
		body=mix(body,teal,.68);
		white=floor(white*5.+.5)/5.;
	}
	ALBEDO=mix(body*(1.-.32*glint),spray_white.rgb,white);
	AO=ambient;
	AO_LIGHT_AFFECT=.13;
	ROUGHNESS=mix(.34,.72,white);
	METALLIC=0.;
	SPECULAR=0.;
	// Preserve the gold ribbon while preventing a white disk in LDR.
	vec3 scattering=vec3(.049,.202,.153)*(1.-t)*inbound*lobe*wall_volume;
	vec3 membrane=vec3(0.);
#ifdef V2_LIP
	// Light behind a curved sheet crosses its measured thickness. Ambient
	// from the exposed sky remains available when the low sun is tangential.
	// Colour is transmission plus single-scatter, not painted white streaks.
	// Evaluate incoming light on the side opposite the eye. "Exterior" is
	// not that side when the viewer is shoreward of a falling film: using
	// the exterior normal there incorrectly darkens true backlighting.
	vec3 source_normal=-normal;
	float to_sun=dot(source_normal,sun);
	float sunlight=smoothstep(-.14,.86,to_sun);
	float sky_window=smoothstep(-.18,.82,source_normal.y);
	float volume_detail=tide.a*.54+flutter.a*.40+length(gradient)*.06;
	float local_veil=mix(.70,1.24,volume_detail);
	float source_leg=wall_width/max(.16,.18+.82*abs(to_sun));
	// Small entrained bubbles shorten the clear optical path without
	// drawing a white texture over the falling curtain.
	vec3 film_extinction=absorption_rgb+vec3(1.18*grain_foam);
	vec3 path_tr=sea_transmittance(film_extinction,(film_path+source_leg)*local_veil);
	float sky_aperture=mix(.32,1.0,sky_window);
	vec3 incident_sky=mix(vec3(.049,.210,.262),vec3(.095,.390,.424),sky_window)*sky_aperture;
	vec3 incident_sun=sun_tint.rgb*vec3(.103,.397,.355)*sunlight;
	float backscatter=mix(.63,1.,lobe);
	vec3 lit_film=path_tr*(incident_sky*.48+incident_sun*backscatter*.94);
	membrane=lit_film*sheet*free_film*thin_volume*(.63+.55*volume_detail)*(1.-sheen*.66)*(1.-white*.92);
	// From within the hollow the viewer looks up through the thin roof.
	// Use a low-frequency incident sky colour, filtered through the sheet;
	// this is not screen-space refraction and cannot reveal hidden actors.
	vec3 beyond=normalize(mix(-view,refracted,.25));
	float open_above=smoothstep(-.06,.40,beyond.y)*sky_window;
	membrane+=coast_radiance(beyond,6.)*path_tr*open_above*
		(sheet*free_film)*(1.-sheen)*(1.-white)*.68;
	scattering+=vec3(.031,.153,.128)*(1.-path_tr)*backscatter*
		(.18+.82*sunlight)*sheet*free_film;
#endif
	// Entrained air scatters the surrounding daylight even on the lee side.
	// The sea face remains water, not diffuse painted foam under a low sun.
	vec3 indirect_foam=spray_white.rgb*(.075+.095*ambient)*white;
	EMISSION=indirect_foam+membrane+sky*reflected*(1.-white)+(scattering*(1.-white)+sun_tint.rgb*glint*.91)*
		(1.-.44*max(roof_contact,enclosed));
}
#endif
