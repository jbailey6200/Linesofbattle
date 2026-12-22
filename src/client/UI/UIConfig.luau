--!strict
-- Switches for the HUD.
local UIConfig = {}

-- The touch layout: "small" (phone layout v3, Dec 22: round buttons by the right thumb,
-- docs/ui/phone-small), "dial" (the corner dial, docs/ui/phone-dial), or "old" (plates in rows by
-- Roblox's jump button, card top left, formation strip).
UIConfig.PHONE_LAYOUT = "small" :: "small" | "dial" | "old"

return UIConfig
