-- The valley: a hill for every week, going from far and pale to near and dark, and somebody
-- walking along them a day at a time.
local Scene = require("tindle/scene")
local px = require("tindle/page").px

local Valley = { title = "Valley", grows = true }

function Valley.shape(o, roll, k)
    local tall, weeks, w = o.tall or 1, {}, o.W / 1264
    local far = { Scene.peaks(o.W, o.first - 34 * k * tall, 190 * k * tall, roll, 5), Scene.peaks(o.W, o.first + 6 * k, 120 * k * tall, roll, 7) }
    for i = 1, o.weeks do weeks[i] = Scene.crest(o.W, o.first + (i - 1) * o.pitch, roll, { { 1150 * w, 17 * k }, { 520 * w, 9 * k }, { 210 * w, 3.2 * k }, { 47 * w, 0.9 * k } }) end
    return far, weeks
end

function Valley.today(bb, o, x, y, size, lamp)
    Scene.stand(bb, "walker", x, y + px(6), px(78) * size, 0x16, 250)
    if lamp then Scene.round(bb, x + px(25) * size, y - px(36) * size, px(12) * size, px(15) * size, px(5), 255) end
end

return Valley
