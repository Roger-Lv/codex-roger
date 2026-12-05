shader_type spatial;
render_mode cull_disabled,shadows_disabled;
uniform sampler2D complexion : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_data : hint_default_white, filter_linear_mipmap;
uniform float relief = 0.32;
uniform bool face_map=false;
uniform bool female=true;
uniform vec3 strain=vec3(0.);
float furrow(vec2 xy,vec2 center,vec2 radius,float freq,float curve){
    vec2 d=(xy-center)/radius;
    return exp(-dot(d,d)*1.4)*sin(d.y*freq+curve*d.x*d.x);
}
void fragment(){
    vec3 base = texture(complexion,UV).rgb;
    float texture_fold=0.;
    if(face_map){
        vec2 xy=vec2((UV.x-.5)*6.283,(1.-UV.y));
        texture_fold+=strain.x*furrow(xy,vec2(0.,female?.51:.48),vec2(.42,.066),13.,2.);
        texture_fold+=strain.y*furrow(xy,vec2(0.,female?.69:.68),vec2(.23,.05),7.,1.);
        texture_fold+=strain.z*furrow(vec2(abs(xy.x),xy.y),vec2(.55,female?.76:.76),vec2(.17,.11),5.,4.);
    }
    ALBEDO = base * (.75-.033*texture_fold);
    EMISSION = base * .245;
    NORMAL_MAP = texture(pores,UV).rgb;
    NORMAL_MAP.y=clamp(NORMAL_MAP.y+.085*texture_fold,0.,1.);
    NORMAL_MAP_DEPTH = relief;
    ROUGHNESS = mix(.56,texture(surface_data,UV).g,.45);
    SPECULAR = .22;
}
void light(){
    float incidence = dot(NORMAL,LIGHT);
    float soft = clamp((incidence+.68)/1.68,0.0,1.0);
    DIFFUSE_LIGHT += soft * ATTENUATION * LIGHT_COLOR / PI;
    float h = max(dot(NORMAL,normalize(LIGHT+VIEW)),0.);
    SPECULAR_LIGHT += .014 * pow(h,32.) * ATTENUATION * LIGHT_COLOR;
}
