-- Times e-ink waveform modes on i.MX6 Kindles (KT3 and similar), using KOReader's own driver bindings.
-- Run on the Kindle from /mnt/us/koreader while KOReader is idle:
--   LD_LIBRARY_PATH=libs ./luajit /tmp/wfbench-mx6.lua 3 > /tmp/wfbench.csv
-- Draws synthetic text-like pages, then puts the original screen back. Uses only update
-- and wait requests that KOReader already sends; no driver setting is changed.
local ffi = require("ffi")
local bit = require("bit")
local C = ffi.C
require("ffi/linux_fb_h")
require("ffi/posix_h")
require("ffi/mxcfb_kindle_h")

local ROUNDS = tonumber(arg[1]) or 5
local AREA = arg[2] or "all" -- all, page or key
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

-- Two different "pages": rows of antialiased word-like blocks.
local function make_page(seed)
    local p = ffi.new("uint8_t[?]", size, 0xFF)
    math.randomseed(seed)
    for top = 80, H - 100, 48 do
        local x = 70
        while x < W - 150 do
            local w = math.random(25, 130)
            for y = top, top + 21 do
                for i = x, x + w - 1 do
                    local k = (i + seed * 3) % 9
                    p[y * stride + i] = k < 3 and 0x00 or (k == 3 or k == 8) and 0x77 or 0xFF
                end
            end
            x = x + w + 16
        end
    end
    return p
end
local pages = { make_page(1), make_page(2) }

local marker = 0x5000
local upd = ffi.new("struct mxcfb_update_data")
local done = ffi.new("struct mxcfb_update_marker_data")
local sub = ffi.new("uint32_t[1]")
local function refresh(wfm, mode, x, y, w, h)
    marker = marker + 1
    ffi.fill(upd, ffi.sizeof(upd))
    upd.update_region.left, upd.update_region.top = x, y
    upd.update_region.width, upd.update_region.height = w, h
    upd.waveform_mode, upd.update_mode, upd.update_marker = wfm, mode, marker
    upd.temp = C.TEMP_USE_AUTO
    upd.hist_bw_waveform_mode, upd.hist_gray_waveform_mode = C.WAVEFORM_MODE_DU, C.WAVEFORM_MODE_GC16
    if wfm == C.WAVEFORM_MODE_DU then upd.flags = C.EPDC_FLAG_FORCE_MONOCHROME end
    local t0 = now()
    local r1 = C.ioctl(fd, C.MXCFB_SEND_UPDATE, upd)
    local t1 = now()
    sub[0] = marker
    local r2 = C.ioctl(fd, C.MXCFB_WAIT_FOR_UPDATE_SUBMISSION, sub)
    local t2 = now()
    done.update_marker, done.collision_test = marker, 0
    local r3 = C.ioctl(fd, C.MXCFB_WAIT_FOR_UPDATE_COMPLETE, done)
    local t3 = now()
    return t1 - t0, t2 - t0, t3 - t0, (r1 >= 0 and r2 >= 0 and r3 >= 0) and "ok" or "ioctl_error"
end
local function show(p) ffi.copy(fb, p, size) end

local P, F = C.UPDATE_MODE_PARTIAL, C.UPDATE_MODE_FULL
local cases = {
    { "REAGL_full(koreader page turn)", C.WAVEFORM_MODE_REAGL, F },
    { "REAGL_partial", C.WAVEFORM_MODE_REAGL, P },
    { "GL16_partial", C.WAVEFORM_MODE_GL16, P },
    { "AUTO_partial", C.WAVEFORM_MODE_AUTO, P },
    { "DU_partial(koreader fast)", C.WAVEFORM_MODE_DU, P },
    { "A2_partial(koreader key flash)", C.WAVEFORM_MODE_A2, P },
    { "GL16_FAST_partial", C.WAVEFORM_MODE_GL16_FAST, P },
    { "GC16_FAST_partial(koreader ui)", C.WAVEFORM_MODE_GC16_FAST, P },
    { "GC16_partial", C.WAVEFORM_MODE_GC16, P },
    { "GC16_full(koreader flash)", C.WAVEFORM_MODE_GC16, F },
}
print("area,case,round,ioctl_ms,submitted_ms,complete_ms,status")
local ok, err = pcall(function()
    -- Rounds are interleaved so temperature drift affects every mode equally.
    for round = 1, ROUNDS do
        for _, c in ipairs(AREA ~= "key" and cases or {}) do
            show(pages[1]); refresh(C.WAVEFORM_MODE_GC16, F, 0, 0, W, H)
            show(pages[2])
            local a, b, d, s = refresh(c[2], c[3], 0, 0, W, H)
            print(("page,%s,%d,%.1f,%.1f,%.1f,%s"):format(c[1], round, a, b, d, s))
        end
        for _, c in ipairs(AREA ~= "page" and cases or {}) do -- about one keyboard key (#16362)
            -- Start each case from the same settled content, or there may be nothing to update
            show(pages[1]); refresh(C.WAVEFORM_MODE_GC16, F, 80, 600, 56, 64)
            show(pages[2])
            local a, b, d, s = refresh(c[2], c[3], 80, 600, 56, 64)
            print(("key,%s,%d,%.1f,%.1f,%.1f,%s"):format(c[1], round, a, b, d, s))
        end
        io.stdout:flush()
    end
end)
show(saved); refresh(C.WAVEFORM_MODE_GC16, F, 0, 0, W, H)
C.munmap(map, size); C.close(fd)
if not ok then io.stderr:write(tostring(err), "\n") os.exit(1) end
