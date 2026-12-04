#ifndef WF_WATER_LIB
#define WF_WATER_LIB
#include "/lib/sky.glsl"
#include "/lib/clouds.glsl"
uniform sampler2D depthtex1;
vec3 wfViewPosition(vec2 uv, float depth) {
    vec4 p = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    return p.xyz / (abs(p.w) > 1e-6 ? p.w : 1e-6);
}
#include "/lib/water_reflection.glsl"
vec3 wfWaterNormal(vec3 normal, vec3 absolutePosition) {
#if WATER_WAVES > 0
    // Animate normals in world space so the block boundaries stay watertight.
    vec2 p = absolutePosition.xz;
    float t = frameTimeCounter;
    vec2 primary = vec2(0.34, 0.83);
    vec2 crossing = vec2(-0.74, 0.42);
    vec2 slope = 0.105 * primary * cos(dot(p, primary) - t * 0.95)
               + 0.064 * crossing * cos(dot(p, crossing) - t * 0.68);
#if WATER_WAVES == 2
    vec2 ripples = vec2(1.04, 1.89);
    float fade = 1.0 - smoothstep(30.0, 75.0, length(absolutePosition - cameraPosition));
    slope += 0.016 * ripples * cos(dot(p, ripples) + t * 1.25) * fade;
#endif
    return wfNormalize(normal - vec3(slope.x, 0.0, slope.y) * WAVE_STRENGTH * max(normal.y, 0.0));
#else
    return normal;
#endif
}

#if WATER_WAVES == 2 && WF_DIMENSION == 0
float wfCaustics(vec3 bottom, float waterDepth, vec3 sunDir) {
    vec2 p = (bottom.xz + cameraPosition.xz) * 2.8;
    p += sunDir.xz * waterDepth / max(sunDir.y, 0.25);
    float t = frameTimeCounter;
    float a = sin(p.x + 0.62 * p.y + sin(p.y * 1.11 + t * 0.72) - t * 0.85);
    float b = sin(p.y - 0.55 * p.x + sin(p.x * 0.85 - t * 0.64) + t * 0.67);
    float ridge = 1.0 - smoothstep(0.02, 0.24, abs(a * a - b * b));
    return ridge * smoothstep(0.04, 0.30, waterDepth) * exp(-waterDepth * 0.82);
}
#endif

vec4 wfWaterSurface(vec3 position, vec3 normal, vec3 biomeTint, vec3 surfaceTexture, vec2 lm,
                    out vec3 tintLinear, out vec3 tintResponse) {
    float horizontal = clamp(abs(normal.y), 0.0, 1.0);
    bool aboveWater = isEyeInWater != 1;
    normal = wfWaterNormal(normal, position + cameraPosition);
    if (!aboveWater) normal = -normal;
    vec3 viewDirection = wfNormalize(-position);
    vec3 reflected = reflect(-viewDirection, normal);
    float facing = clamp(dot(normal, viewDirection), 0.0, 1.0);
    float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 4.0);
    float skyAccess = wfBlockLevel(lm.y);
    float reflectionWeight = fresnel * skyAccess * horizontal * horizontal * (aboveWater ? 1.0 : 0.28);

    vec3 waterTint = mix(biomeTint, vec3(0.12, 0.44, 0.50), 0.23 * horizontal);
    float tintLuma = wfLuma(waterTint);
    vec3 tint = clamp(mix(vec3(tintLuma), waterTint, WATER_SATURATION), vec3(0.015), vec3(1.0));
    tintLinear = wfLinear(tint);
    // Retain the animated flow texture on block sides and waterfalls.
    float textureDetail = mix(0.60 + 0.65 * wfLuma(surfaceTexture), 0.92 + 0.08 * wfLuma(surfaceTexture), horizontal);
    float visibility;
    tintResponse = textureDetail * wfLight(position, normal, lm, visibility);

    vec2 uv = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
    float depth = texture(depthtex1, uv).r;
    vec3 bottomView = wfViewPosition(uv, depth);
    float distanceToWater = length(position);
    float thickness = depth >= 0.999999 ? 24.0 : max(length(bottomView) - distanceToWater, 0.0);
    float surfaceOpacity = 0.11 + 0.74 * (1.0 - exp(-thickness * 0.18));
    float fallingOpacity = 0.74 + 0.13 * (1.0 - exp(-thickness * 0.20));
    float absorption = clamp(mix(fallingOpacity, surfaceOpacity, horizontal) / WATER_TRANSPARENCY, 0.08, 0.96);
    vec3 reflection = wfSky(reflected) * vec3(0.84, 0.91, 0.95);
    vec3 highlights = vec3(0.0);

#if WATER_REFLECTIONS > 0 && WF_DIMENSION == 0
    float reflectionFade = 1.0 - smoothstep(48.0, 96.0, distanceToWater);
    if (aboveWater && reflectionWeight > 0.035 && reflected.y > 0.015) {
#if WATER_REFLECTIONS == 2
        reflection = wfClouds(reflection, reflected);
#endif
        if (reflectionFade > 0.0) {
            vec4 hit = wfSceneReflection(position, reflected);
            reflection = mix(reflection, hit.rgb, hit.a * reflectionFade * smoothstep(0.015, 0.07, reflected.y));
        }
    }
    if (aboveWater && horizontal > 0.0) {
        vec3 sunDir = wfSunDir();
        float alignment = clamp(dot(reflected, sunDir), 0.0, 1.0);
        float sunLobe = 1.65 * pow(alignment, 1450.0) + 0.18 * pow(alignment, 100.0);
        float moonLobe = 0.055 * pow(max(dot(reflected, wfMoonDir()), 0.0), 180.0);
        highlights += (wfSunColor(sunDir) * sunLobe * SUN_INTENSITY * smoothstep(0.0, 0.075, sunDir.y)
                    + vec3(0.29, 0.43, 0.64) * moonLobe * (1.0 - wfDay()))
                    * horizontal * smoothstep(0.15, 0.8, skyAccess) * visibility * (1.0 - rainStrength);
    }
#endif

#if WATER_WAVES == 2 && WF_DIMENSION == 0
    if (aboveWater && horizontal > 0.5 && thickness > 0.02 && thickness < 12.0 && distanceToWater < 45.0) {
        vec3 bottom = (gbufferModelViewInverse * vec4(bottomView, 1.0)).xyz;
        vec3 sunDir = wfSunDir();
        float daylight = smoothstep(0.06, 0.35, sunDir.y) * (1.0 - rainStrength);
        float caustics = wfCaustics(bottom, position.y - bottom.y, sunDir);
        caustics *= (1.0 - smoothstep(6.0, 12.0, thickness)) * (1.0 - smoothstep(22.0, 45.0, distanceToWater));
        vec3 bottomColor = vec3(0.18, 0.23, 0.25);
#if WATER_REFLECTIONS > 0
        bottomColor = textureLod(colortex3, uv, 0.0).rgb;
#endif
        highlights += wfSunColor(sunDir) * min(bottomColor, vec3(1.0)) * caustics * 0.60
                    * daylight * visibility * skyAccess * (1.0 - absorption) * (1.0 - reflectionWeight);
    }
#endif

    // Compose diffuse absorption and Fresnel in premultiplied form, then return
    // straight alpha for Iris. Preserve that same coefficient for biome blending.
    float diffuseWeight = absorption * (1.0 - reflectionWeight);
    float opacity = diffuseWeight + reflectionWeight;
    tintResponse *= diffuseWeight / opacity;
    vec3 color = tintLinear * tintResponse + (reflection * reflectionWeight + highlights) / opacity;
    return vec4(color, opacity);
}
vec4 wfWater(vec3 position, vec3 normal, vec3 biomeTint, vec3 surfaceTexture, vec2 lm) {
    vec3 tintLinear, tintResponse;
    return wfWaterSurface(position, normal, biomeTint, surfaceTexture, lm, tintLinear, tintResponse);
}
#endif
