shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,depth_draw_never,shadows_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;
uniform vec4 board_rail;
uniform sampler2D lather : repeat_enable,filter_linear_mipmap;
varying float veil;
varying float roll;
void vertex(){
 int i=INSTANCE_ID;
 if(i>=164){
  // Divert distant puffs already in this batch to the board. The loaded rail
  // throws a short fan above the water; no wet hull means no new airborne jet.
  float birth=fract(float(i)*.618034),age=fract(2.4*sea_time+birth);
  float rail=board_rail.z,side=abs(rail)>.12 ? sign(rail) : (mod(float(i),2.)*2.-1.);
  vec2 dir=board_rail.xy/max(length(board_rail.xy),.01);
  vec2 lateral=vec2(-dir.y,dir.x)*side;
  vec2 hot=focus-dir*(.18+age*(1.9+1.9*birth))+lateral*(.27+age*(.78+1.4*abs(rail)));
  vec4 surface=v3_ocean(hot,sea_time);
  float rise=(.74+.92*abs(rail))*age*(1.-age)*3.;
  float size=(.07+.29*age)*(.68+.56*birth);
  vec3 c=vec3(hot.x,surface.x+.03+rise,hot.y);
  c+=INV_VIEW_MATRIX[0].xyz*(UV.x-.5)*size*2.1+INV_VIEW_MATRIX[1].xyz*(.5-UV.y)*size;
  VERTEX=c;veil=board_rail.w*(.44+.5*abs(rail))*smoothstep(.0,.13,age)*(1.-smoothstep(.39,1.,age));roll=birth*6.;
 } else {
 // One population follows the breaking wave near the board; the other
 // follows the outer reef. A shoreward barrel can have a different crest ID.
 bool nearby=i<108;
 float cell=nearby ? mod(float(i)+floor(focus.x*1.25),108.) : mod(float(i)+floor(focus.x*.6),56.);
 float x=nearby ? (floor(focus.x*1.25)-54.+cell)*.8 : (floor(focus.x*.6)-28.+cell)/.6;
 float seed=fract(sin(floor(x)*83.13)*719.37);
 float clock=sea_time*(.66+.22*seed)+seed*13.;
 float age=fract(clock);
 x+=(seed-.5)*.8;
 // The same 192 particles carry two distinct events: wind shearing off
 // the crown and a fuller aerated plume where the sheet meets the face.
 float impact=step(.49,seed);
 float emit=mix(.37+.18*seed,.93+.05*seed,impact);
 float birth_time=sea_time-age*.50;
 float breaker_id=v3_id(x,nearby ? focus.y : V3_REEF,birth_time);
 vec3 ignored;
 float material_u;
 vec4 lip=v3_lip_id(x,emit,birth_time,breaker_id,ignored,material_u);
 float loft=(2.5+2.7*seed)*age-2.40*age*age;
 vec3 c=lip.xyz+vec3((1.1+1.3*seed)*age,.08+loft, (impact*2.-.95)*age);
 vec3 off=INV_VIEW_MATRIX[0].xyz*(UV.x-.5)*(.65+2.95*age)
    +INV_VIEW_MATRIX[1].xyz*(.5-UV.y)*(.32+1.26*age+.62*impact);
 VERTEX=c+off;
 float physical_source=mix(1.,smoothstep(.85,.96,material_u),impact);
 veil=lip.w*physical_source*smoothstep(0.,.18,age)*(1.-smoothstep(.38,1.,age))*(.46+.30*impact);
 roll=seed*6.;
 }
}
void fragment(){
 vec2 d=(UV-.5)*2.;
 vec3 mist=texture(lather,UV*.37+roll*.18).rgb;
 float cloud=1.-dot(d,d)+.55*(mist.b-.45);
 ALBEDO=mix(vec3(.63,.82,.83),vec3(.99,.98,.85),mist.g);
 ALPHA=veil*smoothstep(.08,.72,cloud)*(.35+.65*mist.b);
}
