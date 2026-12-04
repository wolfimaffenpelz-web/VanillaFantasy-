#include "/lib/options.glsl"
#if WATER_REFLECTIONS > 0
/* DRAWBUFFERS:3 */
/*
const int colortex3Format = RGBA16F;
*/
uniform sampler2D colortex0;
#endif
void main() {
#if WATER_REFLECTIONS > 0
    // Iris runs deferred before drawing translucent terrain.
    gl_FragData[0] = texelFetch(colortex0, ivec2(gl_FragCoord.xy), 0);
#else
    discard;
#endif
}
