shader_type spatial;
render_mode world_vertex_coords,cull_disabled;
uniform sampler2D pigment:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D relief:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D surface_map:hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 tint:source_color=vec4(1.);
uniform float rough=0.58;
uniform float normal_depth=.48;
uniform bool vertex_pigment=false;
uniform bool fibrous=false;
uniform bool constrain=true;
uniform bool diagnostic=false;
uniform int count=0;
uniform vec4 starts[8];
uniform vec4 ends[8];
varying float correction;
void vertex(){
    correction=0.;
    float pin=smoothstep(.02,.34,UV2.x);
    if(pin>.0001){
        vec3 initial=VERTEX;
        for(int pass=0;pass<10;pass++){
            float worst=0.;
            for(int i=0;i<count;i++){
                vec3 ab=ends[i].xyz-starts[i].xyz;
                vec3 axis=starts[i].xyz+ab*clamp(dot(VERTEX-starts[i].xyz,ab)/max(dot(ab,ab),.00000001),0.,1.);
                vec3 d=VERTEX-axis;
                float len=length(d);
                float extent=starts[i].w*(.72+.28*pin)+.0015*pin;
                if(len<extent && len>.000001){worst=max(worst,extent-len);VERTEX+=d*(extent/len-1.);}
            }
            if(worst<.00001)break;
        }
        vec3 attempt=VERTEX;
        float residual=0.;
        for(int i=0;i<count;i++){vec3 ab=ends[i].xyz-starts[i].xyz;vec3 d=attempt-starts[i].xyz-ab*clamp(dot(attempt-starts[i].xyz,ab)/max(dot(ab,ab),.00000001),0.,1.);residual=max(residual,starts[i].w*(.72+.28*pin)+.0015*pin-length(d));}
        if(residual>.00001){
            vec3 direction=normalize((attempt-initial)+vec3(.00013,.00004,.00009));
            for(int hop=0;hop<32;hop++){
                float depth=0.;
                for(int i=0;i<count;i++){vec3 ab=ends[i].xyz-starts[i].xyz;vec3 d=VERTEX-starts[i].xyz-ab*clamp(dot(VERTEX-starts[i].xyz,ab)/max(dot(ab,ab),.00000001),0.,1.);depth=max(depth,starts[i].w*(.72+.28*pin)+.0015*pin-length(d));}
                if(depth<.00001)break;VERTEX+=direction*max(.002,depth);
            }
        }
        // Overlapping non-convex unions can trap cyclic projections. A support bound
        // always brackets an outside point. Bisection keeps the last valid endpoint.
        float left_depth=0.;
        for(int i=0;i<count;i++){vec3 ab=ends[i].xyz-starts[i].xyz;vec3 d=VERTEX-starts[i].xyz-ab*clamp(dot(VERTEX-starts[i].xyz,ab)/max(dot(ab,ab),.00000001),0.,1.);left_depth=max(left_depth,starts[i].w*(.72+.28*pin)+.0015*pin-length(d));}
        if(left_depth>.00001){
            vec3 direction=normalize(VERTEX-initial+vec3(.00013,.00004,.00009));float hi=0.;
            for(int i=0;i<count;i++){hi=max(hi,max(dot(starts[i].xyz-VERTEX,direction),dot(ends[i].xyz-VERTEX,direction))+starts[i].w+.002);}
            float lo=0.;
            for(int i=0;i<12;i++){float mid=(hi+lo)*.5;vec3 cp=VERTEX+mid*direction;bool inside=false;
                for(int k=0;k<count;k++){vec3 ab=ends[k].xyz-starts[k].xyz;vec3 d=cp-starts[k].xyz-ab*clamp(dot(cp-starts[k].xyz,ab)/max(dot(ab,ab),.00000001),0.,1.);if(length(d)<starts[k].w*(.72+.28*pin)+.0015*pin)inside=true;}
                if(inside)lo=mid;else hi=mid;
            }
            VERTEX+=direction*hi;
        }
        correction=length(VERTEX-initial);
        if(!constrain)VERTEX=initial;
    }
}
void fragment(){
    vec3 c=texture(pigment,UV).rgb*tint.rgb;
    if(vertex_pigment)c*=COLOR.rgb;
    ALBEDO=c;ROUGHNESS=clamp(rough*texture(surface_map,UV).g,.26,.96);
    NORMAL_MAP=texture(relief,UV).rgb;NORMAL_MAP_DEPTH=normal_depth;
    if(fibrous){
        ROUGHNESS=max(ROUGHNESS,.49);
        NORMAL_MAP_DEPTH=min(NORMAL_MAP_DEPTH,.39);
    }
    SPECULAR=fibrous?.18:.22;ANISOTROPY=fibrous?.38:.04;
    if(diagnostic&&correction>.0004){ALBEDO=mix(c,vec3(.92,.22,.035),smoothstep(.0004,.009,correction));EMISSION=vec3(.08,.012,.002);}
}
