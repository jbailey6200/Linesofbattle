--!strict
-- Switches for the HUD.
local UIConfig = {}

-- The touch layout: "small" (phone layout v3, Dec 22: round buttons by the right thumb,
-- docs/ui/phone-small), "dial" (the corner dial, docs/ui/phone-dial), or "old" (plates in rows by
-- Roblox's jump button, card top left, formation strip).
UIConfig.PHONE_LAYOUT = "small" :: "small" | "dial" | "old"

-- The battle HUD: "brass" (Jeremy's concept, Dec 22, docs/ui/brass) or "belt" (the plates before it,
-- with PHONE_LAYOUT on touch).
UIConfig.HUD = "brass" :: "brass" | "belt"
-- The HUD's picture sheet: "rbxassetid://...".
-- docs/ui/forge/hud_sheet.png, uploaded private (Jeremy Dec 22). The brass one, docs/ui/brass/hud_sheet.png,
-- is rbxassetid://75484770753765 (set HUD_FORGE = false with it).
UIConfig.HUD_SHEET = "rbxassetid://78301713691945"
-- The lobby's icons: docs/ui/forge/lobby/lobby_icons.png, uploaded private (Jeremy's yes, Dec 23).
-- Empty: the plain-frame icons stand in (UI/Lobby/LobbyIcons).
UIConfig.LOBBY_ICONS = "rbxassetid://134689343615437"
-- Is it the sheet with the ForgeGUI frames? They have parts the brass one doesn't (UI/Sheet).
UIConfig.HUD_FORGE = true :: boolean
-- The line under the stamina bar saying what my AI pair is doing ("With the 3rd: Even, firing on
-- the 4th") and the "Your place" line on the ground: for testing only (Jeremy Dec 23). Off in normal play;
-- a test build turns them on with the
-- Workspace attribute ShowAIPlan.
UIConfig.AI_PLAN_LINE = false :: boolean

-- The new uniform set (Dec 24, Config/UniformKit, Render/UniformKit): every foot soldier, a player's
-- regiment and the bots alike, wears a coat cut picture, hat and worn kit of MeshParts. false: the
-- old dress (the pack uniform, or the flat test uniform with FlatUniforms), to compare frame rates.
-- A test build can set it with the Workspace attribute NewUniforms (true or false).
UIConfig.NEW_UNIFORMS = true :: boolean
-- Bots lighter: regiments no player commands wear only hat and cross-belts, and leave off pieces
-- under Render/UniformKit.LIGHT_MIN (cockades, buckles). Workspace attribute BotsLighter overrides.
UIConfig.BOTS_LIGHTER = false :: boolean

-- The kill marker's picture (Render/KillMarkers): "" builds the red skull and crossbones from shapes
-- in code; an "rbxassetid://..." shows that image once it has loaded (the shapes until then, and
-- for good if it fails). The designer's own skull, uploaded Dec 24 (under moderation review).
UIConfig.KILL_SKULL_IMAGE = "rbxassetid://102190012994281" :: string

return UIConfig
