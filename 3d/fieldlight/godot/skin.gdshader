shader_type spatial;
render_mode cull_disabled;
uniform sampler2D complexion : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_data : hint_default_white, filter_linear_mipmap;
uniform float relief = 0.32;
void fragment(){
    vec3 base = texture(complexion,UV).rgb;
    ALBEDO = base * .75;
    EMISSION = base * .245;
    NORMAL_MAP = texture(pores,UV).rgb;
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
