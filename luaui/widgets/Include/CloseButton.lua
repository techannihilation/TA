-- Draw the same live overlay as Options and Stats after the cached window.
local function isOver(right, top, size, x, y)
    return x >= right-size and x <= right and y >= top-size and y <= top
end

local function draw(right, top, size)
    gl.Color(1, 0.36, 0.26, 0.24)
    gl.Rect(right-size, top-size, right, top)
    gl.Color(1, 1, 1, 1)
end

local function drawHover(right, top, size, x, y)
    if isOver(right, top, size, x, y) then draw(right, top, size) end
end

return {IsOver = isOver, Draw = draw, DrawHover = drawHover}
