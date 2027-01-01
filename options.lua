-- Mod Manager options for Diamond Digging.  Labels stay within 14 characters.
return {
  {
    key = "minimap",
    label = "Radar Map",
    type = "toggle",
    default = true,
    description = "Show the Underground radar in the corner while exploring.",
  },
  {
    key = "gear_screen",
    label = "Gear Screen",
    type = "toggle",
    default = true,
    description = "With Kanto Gear set to SEPARATE SCREENS, mine on Gear's display by touch, like the DS. Has no effect without Kanto Gear or in its other display modes.",
  },
  {
    key = "hd",
    label = "3D Detail",
    type = "choice",
    default = "smooth",
    choices = { { "SMOOTH", "smooth" }, { "SHARP", "sharp" }, { "AS GAME", "off" } },
    description = "HeartGold, SoulSilver, Black and White: how the Underground is drawn. SMOOTH: full resolution, with smooth edges and cleaned-up textures. SHARP: the same, but the textures keep their pixels. AS GAME: like the rest of the game, and the lightest. Characters are never changed.",
  },
}
