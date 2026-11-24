shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float outline_width : hint_range(0.0, 20.0) = 6.0;

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	vec2 size = TEXTURE_PIXEL_SIZE * outline_width;
	
	// 8方向采样周围像素，生成平滑的贴身描边
	float alpha = step(0.5, col.a);
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(size.x, 0.0)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(-size.x, 0.0)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(0.0, size.y)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(0.0, -size.y)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(size.x, size.y)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(-size.x, size.y)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(size.x, -size.y)).a));
	alpha = max(alpha, step(0.5, texture(TEXTURE, UV + vec2(-size.x, -size.y)).a));
	
	vec4 final_color = mix(outline_color, col, step(0.5, col.a));
	COLOR = vec4(final_color.rgb, alpha);
}