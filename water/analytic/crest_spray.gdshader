shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,depth_draw_never,shadows_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;
uniform vec4 board_rail;
uniform vec2 light_style = vec2(0.);
uniform vec4 entry_mark = vec4(0.,0.,-10.,0.);
uniform sampler2D lather : repeat_enable,filter_linear_mipmap;
varying float veil;
varying float roll;
void vertex(){
 int i=INSTANCE_ID;
 float elapsed=sea_time-entry_mark.z;
 bool burst=elapsed>=0. && elapsed<.7 && entry_mark.w>.01;
 if(i>=164 && !burst && board_rail.w<=.01){
  // No contact. Collapse the dry instances before any wave lookup.
  VERTEX=vec3(0.);
  roll=0.; veil=0.;
 } else if(i>=172 && burst){
  // Reuse the rail billboards for a ballistic burst at the landing, even
  // after the board has gone on to the next turn. Gravity closes the arc.
  float seed=fract(float(i)*.618034);
  float a=seed*6.283185;
  float t=elapsed*(1.+.32*seed);
  float speed=1.8+2.3*entry_mark.w;
  vec2 spot=entry_mark.xy+vec2(cos(a),sin(a))*(.2+speed*t);
  float h=v3_ocean(spot,sea_time).x+max(0.,t*(speed*1.35-6.1*t));
  vec3 c=vec3(spot.x,h,spot.y);
  float span=(.23+.72*t)*(.66+seed);
  VERTEX=c+(INV_VIEW_MATRIX[0].xyz*(UV.x-.5)+INV_VIEW_MATRIX[1].xyz*(.5-UV.y)*1.6)*span;
  veil=entry_mark.w*(1.-smoothstep(.19,.7,t));
  roll=seed*7.;
 } else if(i>=164){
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
 // Freeze each plume at the lip that emitted it, so it can drift clear.
 float birth_time=sea_time-age/(.66+.22*seed);
 float breaker_id=v3_id(x,nearby ? focus.y : V3_REEF,birth_time);
 vec3 ignored;
 float material_u;
 vec4 lip=v3_lip_id(x,emit,birth_time,breaker_id,ignored,material_u);
 float loft=(3.1+3.1*seed)*age-4.20*age*age;
 vec3 c=lip.xyz+vec3((1.8+2.4*seed)*age,.08+loft, (impact*3.4-.73)*age);
 vec3 off=INV_VIEW_MATRIX[0].xyz*(UV.x-.5)*(.65+2.95*age)
    +INV_VIEW_MATRIX[1].xyz*(.5-UV.y)*(.32+1.26*age+.62*impact);
 VERTEX=c+off*step(.015,lip.w);
 float physical_source=mix(1.,smoothstep(.85,.96,material_u),impact);
 veil=lip.w*physical_source*smoothstep(0.,.18,age)*(1.-smoothstep(.38,1.,age))*(.63+.27*impact);
 roll=seed*6.;
 }
}
void fragment(){
 vec2 d=(UV-.5)*2.;
 vec3 mist=texture(lather,UV*.43+roll*.18).rgb;
 float cloud=1.-dot(d,d)+.55*(mist.b-.45);
 ALBEDO=mix(vec3(.63,.82,.83),vec3(.99,.98,.85),mist.g);
 ALBEDO*=vec3(1.)+vec3(.035,-.09,-.24)*light_style.x-vec3(.39,.24,.085)*light_style.y;
 ALPHA=veil*smoothstep(.08,.72,cloud)*(.35+.65*mist.b);
}
