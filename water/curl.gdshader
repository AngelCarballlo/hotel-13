shader_type spatial;
// The curling curtain has sealed, separately wound inner and outer walls.
// Reject their backfaces; two coincident walls must not alternate at closeout.
render_mode cull_back, diffuse_burley, specular_disabled;
#include "res://water/water_optics.gdshaderinc"
