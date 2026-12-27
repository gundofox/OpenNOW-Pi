#version 440
// Selected only for a plain RGBA8 SDR source and an 8-bit SDR render target.
// No HDR conversion or second ordered dither/quantization pass.
layout(location = 0) in vec2 videoUv;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform Composition {
    mat4 matrix;
    vec4 bounds;
    vec4 videoRect;
    vec4 parameters;
    vec4 colorParameters;
};
layout(binding = 1) uniform sampler2D videoTexture;
void main()
{
    vec3 color = vec3(0.0);
    if (all(greaterThanEqual(videoUv, vec2(0.0))) &&
        all(lessThanEqual(videoUv, vec2(1.0)))) {
        color = texture(videoTexture, videoUv).rgb;
    }
    // Preserve the standard material's premultiplied opacity and black bars.
    fragColor = vec4(color * parameters.x, parameters.x);
}
