shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 world_position;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 345.45));
    p += dot(p, p + 34.345);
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

float fbm(vec2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        value += noise2(p) * amplitude;
        p *= 2.03;
        amplitude *= 0.5;
    }
    return value;
}

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 p = world_position.xz;
    float macro_noise = fbm(p * 0.055);
    float mid_noise = fbm(p * 0.28);
    float grit = noise2(p * 2.4);
    float grains = hash21(floor(p * 23.0));
    vec3 soil = mix(vec3(0.18, 0.105, 0.052), vec3(0.48, 0.31, 0.16), macro_noise);
    soil = mix(soil, vec3(0.57, 0.40, 0.23), mid_noise * 0.30);
    soil *= 0.83 + grit * 0.25;
    soil = mix(soil, soil * 0.66, smoothstep(0.72, 0.98, grains) * 0.35);

    float shoulder = smoothstep(0.30, 0.49, abs(UV.x - 0.5));
    float rut_left = exp(-pow((UV.x - 0.34) * 25.0, 2.0));
    float rut_right = exp(-pow((UV.x - 0.66) * 25.0, 2.0));
    float ruts = max(rut_left, rut_right);
    soil = mix(soil, soil * 0.74, ruts * 0.18);
    soil = mix(soil, soil * 0.72 + vec3(0.025, 0.018, 0.009), shoulder * 0.72);

    ALBEDO = soil;
    ROUGHNESS = 0.91;
    METALLIC = 0.0;
}
