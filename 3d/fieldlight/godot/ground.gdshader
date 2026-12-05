shader_type spatial;
render_mode cull_back,depth_prepass_alpha;
uniform sampler2D ground_tex : source_color, repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable,filter_linear_mipmap_anisotropic;
varying vec2 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
    vec2 pos=at*0.27+vec2(.20,.70);
    vec3 soil=texture(ground_tex,pos).rgb*vec3(.88,1.03,.75);
    float contact=0.;
    for(int i=0;i<4;i++){
        float x=(i>=2?.385:-.385)+(i%2==0?-.092:.092);
        vec2 delta=(at-vec2(x,.029))*vec2(7.,3.5);
        contact+=exp(-dot(delta,delta)*3.8);
    }
    ALBEDO=soil*(1.-.37*clamp(contact,0.,1.));
    NORMAL_MAP=texture(relief,pos).rgb;NORMAL_MAP_DEPTH=.35;
    ROUGHNESS=.94;
    ALPHA=1.-smoothstep(2.3,5.,length(at));
}
