shader_type canvas_item;

// NVG / thermal overlay. Replaces the vanilla NVG ColorRect shader (see
// VTKNVG.gd for why the swap is safe). The thermal palette lives here: this is
// a canvas pass over the finished frame, so it recolours the whole picture --
// decals and the transparent world included -- in one place.
//
// The colour model is BetterNVG's: one brightness (the max channel), one
// normalised palette tint, brightness through the tint. That is what makes
// every palette a flat single-colour image instead of a five-stop ramp.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 tint : source_color = vec4(0.47, 0.67, 0.51, 1.0);
uniform float noise : hint_range(0.0, 60.0, 1.0) = 4.0;
uniform float vignette : hint_range(0.0, 1.0, 0.1) = 0.1;
uniform float goggleSeparation : hint_range(0.0, 1.0, 0.1) = 0.4;
uniform float goggleSize : hint_range(0.0, 1.0, 0.1) = 0.8;
uniform float goggleAspect : hint_range(0.0, 2.0, 0.1) = 1.6;
uniform float goggleOutline : hint_range(0.0, 0.1, 0.01) = 0.05;

uniform bool thermalMode = false;
// Final image brightness while NVG is on. Applied to the composited overlay.
uniform float nvgWhite : hint_range(0.05, 1.0, 0.05) = 1.0;

// The active palette is one tint colour; `paletteOut` is its output factor.
uniform vec3 paletteTint : source_color = vec3(0.62, 0.22, 1.0);
uniform float paletteOut : hint_range(0.1, 1.0, 0.01) = 0.7;
// One number holds world brightness, the day/snow trims, the daylight factor
// and the vanilla exposure tier. The knee is the daylight highlight shoulder;
// 1.0 is a pass-through, which is the night case.
uniform float inputGain : hint_range(0.05, 8.0, 0.01) = 1.7;
uniform float inputKnee : hint_range(0.3, 1.0, 0.01) = 1.0;
// ESP and mine materials mark their silhouette with a `blend_sub` pass that
// drops the framebuffer alpha. While ESP is on, those pixels keep their exact
// colours; with ESP off the guard changes nothing.
uniform bool espGuard = false;

float Goggles(vec2 uv)
{
	vec2 centerUV = (uv * 2.0 - 1.0);
	centerUV.x *= goggleAspect;
	float G1Distance = length(centerUV - vec2(-goggleSeparation * goggleAspect, 0.0));
	float G2Distance = length(centerUV - vec2(goggleSeparation * goggleAspect, 0.0));
	return min(G1Distance, G2Distance);
}

// C1 highlight shoulder: luminance above the knee bends down toward a bounded
// top, so the palette never receives a flat clipped value for the brightest
// part of the frame. Must run on the UNCLAMPED luminance. Knee 1.0 is a
// pass-through, which is the night case.
float shoulder(float x, float knee)
{
	float k = knee;
	if (k >= 0.999 || x <= k) {
		return x;
	}
	float slope = 0.75;
	float top = k + slope * (1.0 - k);
	float cap = min(0.98, top + 0.18);
	if (x <= 1.0) {
		return k + (x - k) * slope;
	}
	return top + (cap - top) * (1.0 - exp(-(x - 1.0) * slope / (cap - top)));
}

void fragment()
{
	vec4 pixelColor = texture(screen_texture, SCREEN_UV);
	float goggleMask = smoothstep(goggleSize + vignette, goggleSize, Goggles(UV));
	float goggleRim = abs(Goggles(UV) - goggleSize);
	float goggleOutlines = 1.0 - smoothstep(0.0, goggleOutline, goggleRim);
	float x = (SCREEN_UV.x + 1.0) * (SCREEN_UV.y + 1.0) * (TIME * 10.0);
	vec4 noiseEffect = vec4(mod((mod(x, 13.0)) * (mod(x, 123.0)), 0.01) - 0.005) * noise;

	// A marker pixel is a translucent ESP/mine surface that subtracted its
	// alpha from the screen copy. ESP off never sets espGuard, so unrelated
	// translucency is not passed through by accident.
	bool guarded = espGuard && pixelColor.a < 0.9;
	vec4 color;
	if (thermalMode) {
		float luma = max(pixelColor.r, max(pixelColor.g, pixelColor.b));
		float v = guarded ? 0.0 : clamp(shoulder(luma * inputGain, inputKnee), 0.0, 1.0);
		color = guarded ? vec4(pixelColor.rgb, 1.0) : vec4(normalize(paletteTint) * v * paletteOut, 1.0);
	} else {
		color = pixelColor * tint;
	}
	color.a = 1.0;
	if (!guarded) {
		color.rgb *= nvgWhite;
		color += noiseEffect;
	}
	if (guarded) {
		color.rgb = pixelColor.rgb;
	}
	color.rgb *= (1.0 + goggleOutlines);
	COLOR = mix(vec4(0.0, 0.0, 0.0, 1.0), color, goggleMask);
}
