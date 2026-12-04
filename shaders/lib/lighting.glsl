#ifndef WF_LIGHTING
#define WF_LIGHTING
#include "/lib/shadow.glsl"
#include "/lib/handlight.glsl"
vec3 wfSunColor(vec3 sunDir) {
    float warmth = (1.0 - smoothstep(0.06, 0.62, sunDir.y)) * LIGHT_WARMTH;
    return mix(vec3(1.0, 0.97, 0.90), vec3(1.0, 0.72, 0.43), clamp(warmth, 0.0, 1.0));
}
vec3 wfLight(vec3 position, vec3 normal, vec2 lm, out float visibility) {
    float block = wfBlockCurve(wfBlockLevel(lm.x)) * BLOCK_INTENSITY;
    float sky = wfBlockLevel(lm.y);
    vec3 blockColor = mix(vec3(1.0), vec3(1.0, 0.67, 0.36), LIGHT_WARMTH * 0.65);
    vec3 ambient = vec3(0.035, 0.040, 0.050) * CAVE_BRIGHTNESS;
    visibility = 1.0;
#if WF_DIMENSION == 0
    vec3 sunDir = wfSunDir();
    vec3 moonDir = wfMoonDir();
    float day = wfDay();
    ambient += mix(vec3(0.075, 0.105, 0.17) * NIGHT_BRIGHTNESS,
                   vec3(0.17, 0.22, 0.27), day) * sky;
    vec3 lightDir = wfNormalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    visibility = wfShadow(position, normal, lightDir);
    float skyAccess = smoothstep(0.05, 0.45, sky);
    float sunlight = max(dot(normal, sunDir), 0.0) * smoothstep(-0.02, 0.10, sunDir.y);
    float moonlight = max(dot(normal, moonDir), 0.0) * smoothstep(-0.02, 0.10, moonDir.y);
    vec3 direct = wfSunColor(sunDir) * sunlight * SUN_INTENSITY * 1.05
                + vec3(0.34, 0.48, 0.78) * moonlight * MOON_INTENSITY * 0.19;
    ambient += direct * visibility * skyAccess * (1.0 - 0.65 * rainStrength);
#elif WF_DIMENSION == -1
    ambient += vec3(0.14, 0.073, 0.047);
#else
    ambient += vec3(0.105, 0.115, 0.19);
#endif
    // The floor is independent of blocklight; positive levels retain contrast.
    return ambient * AMBIENT_BRIGHTNESS + block * blockColor + vec3(0.35 * nightVision)
         + wfHandLight(position, normal);
}
vec3 wfLight(vec3 position, vec3 normal, vec2 lm) {
    float visibility;
    return wfLight(position, normal, lm, visibility);
}
#endif
