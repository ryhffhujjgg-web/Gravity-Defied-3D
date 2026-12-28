shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.30, 0.34, 0.33);
varying vec3 world_position;
varying vec3 world_normal;

float hash21(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 18.37);
    return fract(p.x * p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    float broad = noise2(world_position.xz * 0.16);
    float fine = noise2(world_position.xz * 1.6);
    float strata = sin(world_position.y * 8.0 + world_position.x * 2.0) * 0.04;
    float variation = 0.78 + broad * 0.28 + fine * 0.10 + strata;
    float face = 0.92 + max(dot(normalize(world_normal), vec3(0.2, 0.95, 0.1)), 0.0) * 0.12;
    ALBEDO = base_color * variation * face;
    ROUGHNESS = 0.94;
    METALLIC = 0.0;
}
