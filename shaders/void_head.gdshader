// The player's void head: unlit black with a purple "event horizon" glow at
// the rim, as if light bends round it. With rim 0 it draws a flat unlit
// colour (his eyes), `energy` times as bright: past 1 it blooms. See scripts/characters/void_head.gd.
shader_type spatial;
render_mode unshaded;
stencil_mode write, compare_always, 2;  // void: his own outline, not the world's, and no smoke rim over it

uniform vec3 core : source_color = vec3(0.0);
uniform vec3 glow : source_color = vec3(0.30, 0.08, 0.42);
uniform vec3 edge : source_color = vec3(0.55, 0.30, 0.75);
uniform float rim = 1.0;
uniform float energy = 1.0;

void fragment() {
	float r = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col = mix(core, glow, smoothstep(0.55, 1.0, r) * rim);
	col += edge * smoothstep(0.88, 1.0, r) * rim;
	ALBEDO = col * energy;
}
