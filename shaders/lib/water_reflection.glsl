#ifndef WF_WATER_REFLECTION_LIB
#define WF_WATER_REFLECTION_LIB
#if WATER_REFLECTIONS > 0 && WF_DIMENSION == 0
uniform sampler2D colortex3; // Opaque HDR scene copied by deferred.

float wfReflectionDepth(vec2 uv) {
    ivec2 size = textureSize(depthtex1, 0);
    float depth = texelFetch(depthtex1, ivec2(uv * vec2(size)), 0).r;
    return depth >= 0.999999 ? far : -wfViewPosition(uv, depth).z;
}

vec4 wfSceneReflection(vec3 position, vec3 direction) {
#if WATER_REFLECTIONS == 2
    const int steps = 24;
    const float maxDistance = 56.0;
#else
    const int steps = 14;
    const float maxDistance = 36.0;
#endif
    vec3 origin = position + vec3(0.0, 0.045, 0.0);
    vec3 viewOrigin = (gbufferModelView * vec4(origin, 1.0)).xyz;
    vec3 viewDirection = mat3(gbufferModelView) * direction;
    vec4 clipOrigin = gbufferProjection * vec4(viewOrigin, 1.0);
    vec4 clipDirection = gbufferProjection * vec4(viewDirection, 0.0);
    float lastFront = 0.0;
    bool wasInFront = false;
    int rejectedHits = 0;
    for (int i = 1; i <= steps; ++i) {
        // Short steps near the water, where thin silhouettes need more coverage.
        float fraction = float(i) / float(steps);
        float distanceAlongRay = 0.06 + maxDistance * fraction * mix(0.07, 1.0, fraction);
        vec4 clip = clipOrigin + clipDirection * distanceAlongRay;
        if (clip.w <= 0.0) break;
        vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
        if (any(lessThanEqual(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) break;
        float gap = -(viewOrigin.z + viewDirection.z * distanceAlongRay) - wfReflectionDepth(uv);
        if (gap < 0.0) {
            lastFront = distanceAlongRay;
            wasInFront = true;
            continue;
        }
        if (!wasInFront) continue;

        float back = distanceAlongRay;
        for (int refine = 0; refine < 4; ++refine) {
            float middle = (lastFront + back) * 0.5;
            clip = clipOrigin + clipDirection * middle;
            vec2 midUV = clip.xy / clip.w * 0.5 + 0.5;
            float midGap = -(viewOrigin.z + viewDirection.z * middle) - wfReflectionDepth(midUV);
            if (midGap < 0.0) lastFront = middle;
            else back = middle;
        }
        clip = clipOrigin + clipDirection * back;
        uv = clip.xy / clip.w * 0.5 + 0.5;
        float sceneDepth = wfReflectionDepth(uv);
        float rayDepth = -(viewOrigin.z + viewDirection.z * back);
        float thickness = 0.10 + sceneDepth * 0.007;
        if (sceneDepth < far && rayDepth - sceneDepth < thickness) {
            vec4 viewRay = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, 0.0, 1.0);
            vec3 hitView = viewRay.xyz * (sceneDepth / max(-viewRay.z, 1e-6));
            vec3 hit = (gbufferModelViewInverse * vec4(hitView, 1.0)).xyz;
            if (hit.y >= position.y - 0.04) {
                vec2 edge = min(uv, 1.0 - uv);
                float confidence = smoothstep(0.0, 0.10, min(edge.x, edge.y));
                confidence *= 1.0 - smoothstep(maxDistance * 0.65, maxDistance, back);
                return vec4(textureLod(colortex3, uv, 0.0).rgb, confidence);
            }
        }
        if (++rejectedHits == 2) break;
        wasInFront = false;
    }
    return vec4(0.0);
}
#endif
#endif
