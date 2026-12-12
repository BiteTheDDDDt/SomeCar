shader_type canvas_item;
render_mode unshaded;

uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength;

// Short outward exposure at the edges only. The car, braking point,
// road ahead and all instruments stay sharp.
void fragment() {
	vec2 ray = SCREEN_UV - vec2(.5, .43);
	float edge = smoothstep(.28, .56, length(ray * vec2(1., .78)));
	if (edge < .001) discard;
	vec2 step_uv = ray * edge * strength * .0038;
	vec3 sum = texture(frame, SCREEN_UV).rgb * 2.;
	sum += texture(frame, SCREEN_UV - step_uv).rgb;
	sum += texture(frame, SCREEN_UV + step_uv).rgb;
	sum += texture(frame, SCREEN_UV - 2. * step_uv).rgb;
	sum += texture(frame, SCREEN_UV + 2. * step_uv).rgb;
	COLOR = vec4(sum / 6., edge);
}
