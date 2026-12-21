// Original Mar de Fondo optical model. Distances are metres, RGB is a
// three-band approximation. Nothing here displaces water or reads a buffer.
float sea_fresnel(float incident_cos, float ior) {
	float k=(ior-1.0)/(ior+1.0);
	float m=1.0-clamp(incident_cos,0.0,1.0);
	float square=m*m;
	return k*k+(1.0-k*k)*square*square*m;
}

vec3 sea_transmittance(vec3 extinction,float path) {
	return exp(-max(vec3(0.0),extinction)*max(0.0,path));
}

// Integrate a constant participating medium along one local optical path.
// Phase term uses a bounded forward lobe, not scene volumetric fog.
float sea_forward_lobe(float alignment) {
	float denom=1.3025-1.10*clamp(alignment,-1.0,1.0);
	float u=inversesqrt(denom);
	return min(0.84,0.092*u*u*u);
}

float sea_ambient_aperture(float bottom_gap,float roof,float inner) {
	float bottom=smoothstep(.04,1.40,max(0.0,bottom_gap));
	float cover=max(clamp(roof,0.0,1.0),.82*clamp(inner,0.0,1.0));
	return (.78+.22*bottom)*(1.0-.58*cover);
}

// Width of the transition from a separate air-backed film to a wetted sheet
// over the bulk. It changes smoothly with optical thickness and local flow.
float sea_detached_film(float separation_m,float thickness_m,float speed_mps) {
	float collar=clamp(.19+1.67*thickness_m+.024*abs(speed_mps),.24,.74);
	return smoothstep(.015,collar,separation_m);
}
