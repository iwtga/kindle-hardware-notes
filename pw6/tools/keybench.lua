-- Replays KOReader's on-screen keyboard updates on MediaTek Kindles (koreader#16362):
-- five taps (180 ms apart by default), each drawing one more letter in a text field.
--   ./luajit /tmp/keybench.lua [rounds] [ms between taps]
local ffi = require("ffi")
local bit = require("bit")
local C = ffi.C
require("ffi/linux_fb_h")
require("ffi/posix_h")
require("ffi/mxcfb_kindle_h")

local ROUNDS = tonumber(arg[1]) or 5
local GAP = tonumber(arg[2]) or 180
local fd = C.open("/dev/fb0", C.O_RDWR)
assert(fd >= 0, "cannot open /dev/fb0")
local finfo, vinfo = ffi.new("struct fb_fix_screeninfo"), ffi.new("struct fb_var_screeninfo")
assert(C.ioctl(fd, C.FBIOGET_FSCREENINFO, finfo) == 0)
assert(C.ioctl(fd, C.FBIOGET_VSCREENINFO, vinfo) == 0)
assert(vinfo.bits_per_pixel == 8, "expected an 8bpp framebuffer")
local W, H, stride = vinfo.xres, vinfo.yres, finfo.line_length
local size = stride * H
local map = C.mmap(nil, size, bit.bor(C.PROT_READ, C.PROT_WRITE), C.MAP_SHARED, fd, 0)
assert(ffi.cast("intptr_t", map) ~= -1, "mmap failed")
local fb = ffi.cast("uint8_t*", map)
local saved = ffi.new("uint8_t[?]", size)
ffi.copy(saved, fb, size)

local ts = ffi.new("struct timespec")
local function now()
    C.clock_gettime(C.CLOCK_MONOTONIC, ts)
    return tonumber(ts.tv_sec) * 1000 + tonumber(ts.tv_nsec) / 1e6
end


local marker = 0x6000
local upd = ffi.new("struct mxcfb_update_data_mtk")
local done = ffi.new("struct mxcfb_update_marker_data")
local sub = ffi.new("uint32_t[1]")
local errors = 0
local function check(r) if r < 0 then errors = errors + 1 end end
local function send(wfm, mode, r)
    marker = marker + 1
    ffi.fill(upd, ffi.sizeof(upd))
    upd.update_region.left, upd.update_region.top = r.x, r.y
    upd.update_region.width, upd.update_region.height = r.w, r.h
    upd.waveform_mode, upd.update_mode, upd.update_marker = wfm, mode, marker
    upd.temp = C.TEMP_USE_AMBIENT
    upd.hist_bw_waveform_mode, upd.hist_gray_waveform_mode = C.MTK_WAVEFORM_MODE_DU, C.MTK_WAVEFORM_MODE_GC16
    check(C.ioctl(fd, C.MXCFB_SEND_UPDATE_MTK, upd))
    return marker
end
local function wait_sub(m) sub[0] = m; check(C.ioctl(fd, C.MXCFB_WAIT_FOR_UPDATE_SUBMISSION, sub)) end
local function wait_done(m) done.update_marker, done.collision_test = m, 0; check(C.ioctl(fd, C.MXCFB_WAIT_FOR_UPDATE_COMPLETE, done)) end
local function fill(r, v) for y = r.y, r.y + r.h - 1 do ffi.fill(fb + y * stride + r.x, r.w, v) end end
local function letter(i) -- grey-edged strokes, like antialiased text
    fill({ x = 180 + i * 60, y = 560, w = 40, h = 40 }, 0x77); fill({ x = 184 + i * 60, y = 564, w = 32, h = 32 }, 0x00)
end

local SCREEN = { x = 0, y = 0, w = W, h = H }
local FIELD = { x = 156, y = 534, w = 959, h = 91 }
local function key(i) return { x = 10 + i * 125, y = 1267, w = 122, h = 103 } end
local A2, AUTO, P = C.MTK_WAVEFORM_MODE_A2, C.WAVEFORM_MODE_AUTO, C.UPDATE_MODE_PARTIAL
local GL16 = C.MTK_WAVEFORM_MODE_GL16

local function flash(k) fill(k, 0x00); send(A2, P, k); C.usleep(1000); fill(k, 0xFF); end
local variants = {
    { "flash_off", function(_, i) letter(i); wait_sub(marker); return send(AUTO, P, FIELD) end },
    { "flash_on(current)", function(k, i)
        flash(k); letter(i); send(A2, P, k); wait_sub(marker); return send(AUTO, P, FIELD) end },
    { "flash_on,GL16_field", function(k, i)
        flash(k); letter(i); send(A2, P, k); wait_sub(marker); return send(GL16, P, FIELD) end },
    { "flash_on,field_first", function(k, i)
        flash(k); letter(i); local m = send(AUTO, P, FIELD); send(A2, P, k); return m end },
    { "flash_on,no_wait", function(k, i)
        flash(k); letter(i); send(A2, P, k); return send(AUTO, P, FIELD) end },
    { "flash_on,no_wait,GL16_field", function(k, i)
        flash(k); letter(i); send(A2, P, k); return send(GL16, P, FIELD) end },
}
print("variant,round,tap,blocked_ms,late_ms,last_letter_done_ms")
local ok, err = pcall(function()
    for round = 1, ROUNDS do
        for n = 1, #variants do
            local v = variants[(n + round) % #variants + 1] -- rotate the order each round
            ffi.fill(fb, size, 0xFF); wait_done(send(C.MTK_WAVEFORM_MODE_GC16, C.UPDATE_MODE_FULL, SCREEN))
            local start, rows, last, m = now(), {}, nil, nil
            for i = 1, 5 do
                local due = start + (i - 1) * GAP
                while now() < due do C.usleep(500) end
                local t0 = now()
                m = v[2](key(i), i)
                last = t0
                rows[i] = { now() - t0, t0 - due }
            end
            wait_done(m)
            local fin = now() - last
            for i, r in ipairs(rows) do print(("%s,%d,%d,%.1f,%.1f,%.1f"):format((v[1]:gsub(",", "+")), round, i, r[1], r[2], fin)) end
            C.usleep(150000)
        end
    end
end)
ffi.copy(fb, saved, size); wait_done(send(C.MTK_WAVEFORM_MODE_GC16, C.UPDATE_MODE_FULL, SCREEN))
C.munmap(map, size); C.close(fd)
io.stderr:write("ioctl errors: ", errors, "\n")
if not ok then io.stderr:write(tostring(err), "\n") os.exit(1) end
