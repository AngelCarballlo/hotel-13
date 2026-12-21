shader_type spatial;
render_mode cull_disabled, depth_draw_always, diffuse_burley, specular_disabled;

#define TRANSLUCENT_SHOAL
#include "res://water/water_optics.gdshaderinc"
