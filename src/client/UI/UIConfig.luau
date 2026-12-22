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
-- Is it the sheet with the ForgeGUI frames? They have parts the brass one doesn't (UI/Sheet).
UIConfig.HUD_FORGE = true :: boolean

return UIConfig
