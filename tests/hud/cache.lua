-- Run with lua5.1 tests/hud/cache.lua from the game root.
local allocations, live, draws, blits, lists, called = 0, {}, 0, 0, 0, 0
local function draw() draws = draws + 1 end
local function noop() end
local env = {
    GL = {ONE=1, SRC_ALPHA=2, ONE_MINUS_SRC_ALPHA=3},
    gl = {
        Color=noop, Clear=noop, Translate=noop, Scale=noop, Texture=noop,
        BlendFuncSeparate=function(a,b,c,d) assert(a==2 and b==3 and c==1 and d==3) end,
        Blending=noop,
        TexRect=function(x,y,r,t,s1,t1,s2,t2)
            assert(r-x==100 and t-y==200 and s1==0 and t1==0 and s2==1 and t2==1)
            blits = blits + 1
        end,
        CreateTexture=function(w,h,options)
            assert(options.fbo)
            allocations = allocations + 1
            live[allocations] = true
            return allocations
        end,
        DeleteTexture=function(id) assert(live[id]) live[id] = nil end,
        RenderToTexture=function(id,fn,...) assert(live[id]) fn(...) end,
        CreateList=function(fn) fn() lists = lists + 1 return lists end,
        CallList=function() called = called + 1 end,
        DeleteList=function() lists = lists - 1 end,
    },
}
local ui = setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)()
local cache = {}
ui.Cache(cache, draw, 0, -200, 100, 200)
for i = 1, 100 do ui.DrawCached(cache) end
assert(draws == 1 and blits == 100)
ui.Cache(cache, draw, 25, 30, 100, 200)
assert(draws == 2 and allocations == 1, "same-size refresh should reuse the texture")
ui.Cache(cache, draw, 25, 30, 150, 300)
assert(allocations == 2 and not live[1] and live[2], "resize must release the old allocation")
-- Recoil may return without invoking the paint callback for an invalid target.
env.gl.RenderToTexture = noop
ui.Cache(cache, draw, 25, 30, 150, 300)
ui.DrawCached(cache)
assert(not next(live) and lists==1 and called==1, "failed target must fall back to a list")
ui.Release(cache)
assert(lists==0)
print("Classic panel cache passed")
