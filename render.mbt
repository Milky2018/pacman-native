///|
fn clamp_color_channel(channel : Int) -> Int {
  if channel < 0 {
    0
  } else if channel > 255 {
    255
  } else {
    channel
  }
}

///|
fn color_from_rgb(r : Int, g : Int, b : Int) -> @srender.Color {
  {
    r: clamp_color_channel(r).reinterpret_as_uint(),
    g: clamp_color_channel(g).reinterpret_as_uint(),
    b: clamp_color_channel(b).reinterpret_as_uint(),
    a: 1.0,
  }
}

///|
fn color_from_hex(hex : String) -> @srender.Color {
  let r = try! @strconv.parse_int(hex[1:3].to_string(), base=16)
  let g = try! @strconv.parse_int(hex[3:5].to_string(), base=16)
  let b = try! @strconv.parse_int(hex[5:7].to_string(), base=16)
  color_from_rgb(r, g, b)
}

///|
fn make_rect(x : Double, y : Double, width : Double, height : Double) -> @smath.Rect {
  {
    position: @smath.Vec2D(x, y),
    size: @smath.Vec2D(width, height),
  }
}

///|
fn draw_filled_rect(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  color : @srender.Color
) -> Unit {
  @backend.draw_rect({
    rect: make_rect(x, y, width, height),
    fill_color: color,
    stroke_color: None,
  })
}

///|
fn draw_text_line(
  text : String,
  x : Double,
  y : Double,
  size : Double,
  color : @srender.Color
) -> Unit {
  @backend.draw_text({
    text,
    position: @smath.Vec2D(x, y),
    style: {
      family: "Arial",
      size,
      color,
      align: @smath.HAlign::Left,
      baseline: @smath.VAlign::Top,
    },
  })
}

///|
fn render_3d_system(_delta : Double) -> Unit {
  let rays = cast_all_rays()
  let wall_height = 64.0
  let distance_scale = 1000.0
  @backend.draw_gradient_rect({
    rect: make_rect(0.0, 0.0, CANVAS_WIDTH, CANVAS_HEIGHT / 2.0),
    color_start: color_from_hex("#2A2A2A"),
    color_end: color_from_hex("#1E1E1E"),
  })
  @backend.draw_gradient_rect({
    rect: make_rect(0.0, CANVAS_HEIGHT / 2.0, CANVAS_WIDTH, CANVAS_HEIGHT / 2.0),
    color_start: color_from_hex("#2F4F2F"),
    color_end: color_from_hex("#1A3A1A"),
  })
  let strip_width = CANVAS_WIDTH / rays.length().to_double()
  for i, ray in rays {
    let wall_height = wall_height * distance_scale / ray.distance
    let wall_top = (CANVAS_HEIGHT - wall_height) / 2
    let strip_x = i.to_double() * strip_width

    // Get texture for this wall (assuming all walls are type 1 for now)
    let texture = get_wall_texture(1)

    // Calculate texture X coordinate - use a fixed value to remove horizontal variation
    let texture_x = 32 // Fixed X coordinate - no horizontal texture movement

    // Sample just a few points and draw larger blocks for performance
    let num_segments = 16 // Only 16 texture samples per wall strip
    let segment_height = wall_height / num_segments.to_double()

    // Calculate world Y position for texture mapping
    let wall_world_height = 64.0 // Standard wall height in world units
    let texture_y_scale = texture.height.to_double() / wall_world_height
    for segment in 0..<num_segments {
      let segment_y = wall_top + segment.to_double() * segment_height

      // Calculate texture Y based on world position, not screen position
      let world_y_offset = segment.to_double() *
        wall_world_height /
        num_segments.to_double()
      let texture_y = (world_y_offset * texture_y_scale).to_int() %
        texture.height
      let texture_color = get_texture_pixel(texture, texture_x, texture_y)

      // Apply distance-based shading
      let shading_factor = @cmp.maximum(0.3, 1.0 - ray.distance / 400.0)

      // Apply side-based shading (vertical walls slightly darker)
      let side_factor = if ray.side is Vertical { 1.0 } else { 0.8 }
      let final_shading = shading_factor * side_factor

      // Parse and apply shading to texture color
      let r = (try! (@strconv.parse_int(texture_color[1:3].to_string(), base=16).to_double() *
      final_shading)).to_int()
      let g = (try! (@strconv.parse_int(texture_color[3:5].to_string(), base=16).to_double() *
      final_shading)).to_int()
      let b = (try! (@strconv.parse_int(texture_color[5:7].to_string(), base=16).to_double() *
      final_shading)).to_int()
      let shaded_color = color_from_rgb(r, g, b)
      draw_filled_rect(
        strip_x,
        segment_y,
        strip_width + 1,
        segment_height + 1, // Add 1 to avoid gaps
        shaded_color,
      )
    }
  }

  // Render dots that were hit by rays
  for i, ray in rays {
    for dot in ray.hit_dots {
      let (distance, angle_diff) = dot
      let strip_x = i.to_double() * strip_width
      let center_x = strip_x + (strip_width + 1) / 2.0
      let x = distance * @math.tan(angle_diff)
      let h = (DOT_RADIUS * DOT_RADIUS - x * x).sqrt()
      let dot_height = h * 1.3 * distance_scale / distance
      let y_offset = 24.0 * distance_scale / distance
      let dot_top = (CANVAS_HEIGHT - dot_height + y_offset) / 2
      draw_filled_rect(
        center_x,
        dot_top,
        strip_width + 1,
        dot_height,
        color_from_hex("#FFFF00"),
      )
    }
  }

  // Render ghosts that were hit by rays
  for i, ray in rays {
    for ghost_hit in ray.hit_ghosts {
      let (ghost_index, distance, angle_diff) = ghost_hit
      let strip_x = i.to_double() * strip_width
      let center_x = strip_x + (strip_width + 1) / 2.0
      let x = distance * @math.tan(angle_diff)
      let h = (GHOST_RADIUS * GHOST_RADIUS - x * x).sqrt()
      let ghost_height = h * 1.3 * distance_scale / distance
      let ghost_top = (CANVAS_HEIGHT - ghost_height) / 2

      // Draw ghost as colored rectangle
      draw_filled_rect(
        center_x - (strip_width + 1) / 2.0,
        ghost_top,
        strip_width + 1,
        ghost_height,
        color_from_hex(ghosts[ghost_index].color),
      )
    }
  }
}

///|
fn render_map_system(_delta : Double) -> Unit {
  let scale = 6.0
  let offset_x = 10.0
  let offset_y = 10.0
  let map = get_map()

  // Draw map tiles
  for y in 0..<map.length() {
    for x in 0..<map[y].length() {
      let cell_x = offset_x + x.to_double() * scale
      let cell_y = offset_y + y.to_double() * scale
      if map[y][x] == 1 {
        // Wall
        draw_filled_rect(cell_x, cell_y, scale, scale, color_from_hex("#8B4513"))
      } else {
        // Empty space
        draw_filled_rect(cell_x, cell_y, scale, scale, color_from_hex("#333333"))
      }
    }
  }
  let dot_size = 4.0

  // Draw dots on the map
  for dot in dots {
    if !dot.collected {
      let dot_map_x = offset_x + dot.x / TILE_SIZE * scale - dot_size / 2.0
      let dot_map_y = offset_y + dot.y / TILE_SIZE * scale - dot_size / 2.0
      draw_filled_rect(
        dot_map_x - 1.0,
        dot_map_y - 1.0,
        dot_size,
        dot_size,
        color_from_hex("#FFFF00"), // Yellow dots
      )
    }
  }

  // Draw player position as red dot
  let player_map_x = offset_x +
    player_state.x / TILE_SIZE * scale -
    dot_size / 2.0
  let player_map_y = offset_y +
    player_state.y / TILE_SIZE * scale -
    dot_size / 2.0
  draw_filled_rect(
    player_map_x - 2.0,
    player_map_y - 2.0,
    dot_size,
    dot_size,
    color_from_hex("#00FF00"), // Red dot for player
  )

  // Draw ghosts on minimap
  if !half_dots_collected() {
    return
  }
  for ghost in ghosts {
    let ghost_map_x = offset_x + ghost.x / TILE_SIZE * scale - dot_size / 2.0
    let ghost_map_y = offset_y + ghost.y / TILE_SIZE * scale - dot_size / 2.0
    draw_filled_rect(
      ghost_map_x - 1.5,
      ghost_map_y - 1.5,
      dot_size,
      dot_size,
      color_from_hex(ghost.color), // Use ghost's color
    )
  }
}

///|
fn render_ui_system(_delta : Double) -> Unit {
  // Draw level display in top right corner
  let level_text = "Level: \{current_level.val + 1}"
  draw_text_line(
    level_text,
    CANVAS_WIDTH - 140.0,
    40.0,
    36.0,
    color_from_hex("#FFFFFF"),
  )

  // Draw congratulations message when all levels completed
  if completed_all_levels.val {
    draw_text_line(
      "CONGRATULATIONS!",
      CANVAS_WIDTH / 2.0 - 170.0,
      30.0,
      32.0,
      color_from_hex("#00FF00"), // Gold color
    )
    draw_text_line(
      "You completed all levels!",
      CANVAS_WIDTH / 2.0 - 120.0,
      70.0,
      20.0,
      color_from_hex("#00FF00"), // Green color
    )
  }
}
