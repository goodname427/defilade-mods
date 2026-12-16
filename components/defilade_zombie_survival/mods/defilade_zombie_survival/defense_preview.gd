extends RefCounted

# Draw the full COUNTRY map at twice the card height. Both menus fit the
# square texture inside their cards without stretching the world coordinates.
const PLAN := preload("res://scripts/world/town_plan.gd")
const PICTURE := preload("res://scripts/ui/map_picture.gd")
const WIDTH := 496
const HALF := 260.0
const ORIGIN := Vector2(-HALF, -HALF)
const SCALE := WIDTH / (2.0 * HALF)
const MID := Vector2(WIDTH * 0.5, WIDTH * 0.5)


static func render(seed_value: int, style: int) -> Texture2D:
	return PICTURE.texture(_paint(seed_value, style))


static func _paint(seed_value: int, style: int) -> Image:
	var plan := PLAN.new()
	plan.build(seed_value, HALF, 3, 130.0)
	# MatchConfig.Style orders desert, grass and snow opposite to MapPicture.
	var biome := clampi(3 - style, 0, 2)
	var image := Image.create(WIDTH, WIDTH, false, Image.FORMAT_RGB8)
	image.fill(PICTURE.PAPER[biome])
	for i in plan.towns.size():
		var town: Vector3 = plan.towns[i]
		var center := (Vector2(town.x, town.z) - ORIGIN) * SCALE
		PICTURE._disc(image, center, plan.radius[i] * SCALE, PICTURE.HEIGHT[biome], 0.36)
	for road in plan.roads:
		var ink := PICTURE.ROAD if road.highway else PICTURE.ROAD.lightened(0.25)
		var width := maxi(2, roundi(road.width * SCALE))
		PICTURE._line(image, PackedVector2Array([road.a, road.b]), SCALE, ORIGIN, ink, width)
	# Like the native map cards, mark plots without simulating the final dressing.
	for plot in plan.plots:
		if plot.square or plot.park:
			continue
		var size := plot.rect.size.min(Vector2(12, 9))
		var roof := Rect2(plot.rect.get_center() - size * 0.5, size)
		PICTURE._rect(image, roof, ORIGIN, SCALE, PICTURE.ROOF, 4.0)

	PICTURE._disc(image, MID, 60.0 * SCALE, PICTURE.BLUE, 0.22)
	PICTURE._triangle(image, MID, 18.0, Color.WHITE, true)
	PICTURE._triangle(image, MID, 14.0, PICTURE.BLUE, true)
	for side in 8:
		var outward := Vector2.RIGHT.rotated(side * TAU / 8.0)
		var tip := MID + outward * ((WIDTH * 0.5 - 31.0) / maxf(absf(outward.x), absf(outward.y)))
		var end := tip + outward * 11.0
		var wing := outward.orthogonal() * 12.0
		var chevron := PackedVector2Array([end + wing, tip, end - wing])
		PICTURE._line(image, chevron, 1.0, Vector2.ZERO, PICTURE.RED, 4)
	return image
