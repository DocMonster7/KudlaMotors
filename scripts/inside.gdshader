shader_type spatial;
// The inside of cars: seats, floor, dashboard. The colours are in the points. A little light of its own stands for what the roof and the doors throw back.
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.85; SPECULAR = 0.2; EMISSION = COLOR.rgb * 0.06; }
