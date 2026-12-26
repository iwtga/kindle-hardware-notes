-- Trial for koreader#16362 on black & white MediaTek Kindles. Delete this file and restart KOReader to undo.
-- Non-flashing UI refreshes ask for GL16 instead of AUTO. As that no longer counts as the "ui"
-- waveform, they also skip the wait for the previous (key flash) update.
-- Night mode is left alone: GL16 isn't loaded by the driver there.
local Device = require("device")
local logger = require("logger")
if Device:isKindle() and Device:isMTK() and not Device:hasColorScreen() then
    require("ffi/mxcfb_kindle_h")
    local C = require("ffi").C
    local Screen = Device.screen
    local mech_refresh = Screen.mech_refresh
    Screen.mech_refresh = function(fb, is_flashing, waveform_mode, ...)
        if waveform_mode == fb.waveform_ui and not is_flashing and not fb.night_mode then
            waveform_mode = C.MTK_WAVEFORM_MODE_GL16
        end
        return mech_refresh(fb, is_flashing, waveform_mode, ...)
    end
    logger.info("mtk-ui-gl16 trial patch active")
end
