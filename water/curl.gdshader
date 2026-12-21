shader_type spatial;
// The curling curtain has sealed, separately wound inner and outer walls.
// Reject their backfaces; two coincident walls must not alternate at closeout.
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_disabled;
#define CURL_RIM
#include "res://water/water_optics.gdshaderinc"
