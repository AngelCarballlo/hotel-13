void vertex() {
	if (abs(MODEL_MATRIX[3].x)>.1 || inland_shift>.1) {
		VERTEX.z+=inland_shift*smoothstep(28.,52.,VERTEX.z);
		vec2 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
		if (p.y>28.) {
			float t=clamp((p.y-28.)/21.,0.,1.);
			float fade=t*t*(3.-2.*t);
			float slope_fade=6.*t*(1.-t)/21.;
			vec3 phase=vec3(dot(p,vec2(.057,.032)),dot(p,vec2(.045,-.075)),dot(p,vec2(.132,-.052)));
			vec3 gradient=vec3(-1.30*sin(phase.x),.80*cos(phase.y),-.45*sin(phase.z));
			float dunes=1.9+1.30*cos(phase.x)+.80*sin(phase.y)+.45*cos(phase.z);
			VERTEX.y=.07*p.y+fade*dunes;
			float dx=fade*dot(gradient,vec3(.057,.045,.132));
			float dz=.07+slope_fade*dunes+fade*dot(gradient,vec3(.032,-.075,-.052));
			NORMAL=normalize(vec3(-dx,1.,-dz));
		}
	}
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
