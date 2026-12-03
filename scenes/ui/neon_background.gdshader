shader_type canvas_item;
// Neon backdrop: dark gradient, a perspective grid floor scrolling towards
// the viewer, a magenta horizon glow, scanlines and a vignette.

uniform vec4 base_color : source_color = vec4(0.02, 0.024, 0.05, 1.0);
uniform vec4 grid_near : source_color = vec4(0.13, 0.9, 1.0, 1.0);
uniform vec4 grid_far : source_color = vec4(1.0, 0.17, 0.84, 1.0);
uniform float horizon = 0.58;
uniform float speed = 0.25;
uniform float intensity = 1.0;

void fragment() {
	vec2 uv = UV;
	vec3 col = base_color.rgb + vec3(0.025, 0.0, 0.05) * (1.0 - uv.y);
	if (uv.y > horizon) {
		float d = (uv.y - horizon) / (1.0 - horizon);
		float z = 1.0 / (d + 0.05);
		float gx = abs(fract((uv.x - 0.5) * z * 1.6) - 0.5);
		float gz = abs(fract(z * 0.5 + TIME * speed) - 0.5);
		float fw = fwidth((uv.x - 0.5) * z * 1.6) * 1.5;
		float fz = fwidth(z * 0.5) * 1.5;
		float g = (1.0 - smoothstep(0.0, fw, gx)) + (1.0 - smoothstep(0.0, fz, gz));
		col += mix(grid_far.rgb, grid_near.rgb, d) * g * 0.22 * d * intensity;
	}
	col += grid_far.rgb * exp(-abs(uv.y - horizon) * 30.0) * 0.30 * intensity;
	col *= 0.92 + 0.08 * sin(FRAGCOORD.y * 3.14159);
	vec2 c = uv - 0.5;
	col *= 1.0 - dot(c, c) * 0.9;
	COLOR = vec4(col, 1.0);
}
