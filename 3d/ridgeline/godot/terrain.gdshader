shader_type spatial;
render_mode cull_back,depth_prepass_alpha;
uniform sampler2D soil:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D relief:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec4 feet[4];
varying vec2 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
    vec2 uv=at*.18+vec2(.27,.62);
    vec3 fine=texture(soil,uv).rgb;
    vec3 variation=texture(soil,at*.062+vec2(.31,.12)).rgb;
    float trail=1.-smoothstep(.46,1.8,abs(at.y-at.x*.21+.22*sin(at.x*.72)));
    vec3 base=mix(fine,variation,.28)*mix(vec3(.82,.89,.70),vec3(.95,.88,.74),trail);
    float occl=0.;
    for(int i=0;i<4;i++){vec2 d=at-feet[i].xz;occl+=exp(-dot(d,d)*52.)*.34*exp(-max(0.,feet[i].y-.095)*10.);}
    ALBEDO=base*(1.-min(.62,occl));NORMAL_MAP=texture(relief,uv).rgb;NORMAL_MAP_DEPTH=.52;ROUGHNESS=.91;ALPHA=1.-smoothstep(6.,20.,abs(at.y));
}
