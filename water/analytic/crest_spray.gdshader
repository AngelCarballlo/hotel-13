shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,depth_draw_never,shadows_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;
varying float veil;
varying float roll;
void vertex(){
 int i=INSTANCE_ID;
 float band=floor(focus.x);
 float x=band-96.+float(i);
 float seed=fract(sin(floor(x)*83.13)*719.37);
 float clock=sea_time*(.66+.22*seed)+seed*13.;
 float age=fract(clock);
 x+=(seed-.5)*.8;
 vec4 lip=v3_lip(x,mix(.32,.68,seed),sea_time-age*.55,0);
 vec3 c=lip.xyz+vec3((.9+seed)*age, .1+(2.2+1.4*seed)*age-1.85*age*age,-.19-.85*age);
 vec3 off=INV_VIEW_MATRIX[0].xyz*(UV.x-.5)*(.53+1.52*age)+INV_VIEW_MATRIX[1].xyz*(.5-UV.y)*(.24+.78*age);
 VERTEX=c+off;
 veil=lip.w*smoothstep(0.,.20,age)*(1.-smoothstep(.38,1.,age))*.50;
 roll=seed*6.;
}
void fragment(){
 vec2 d=(UV-.5)*2.;
 float cloud=1.-dot(d,d)+.13*sin(6.*d.x+roll)*cos(5.*d.y-roll);
 ALBEDO=vec3(.90,.96,.93);
 ALPHA=veil*smoothstep(.04,.67,cloud);
}
