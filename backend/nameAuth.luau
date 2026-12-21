-- Name authentication to prevent people from skidding NA and claiming it as their own
-- Renaming NA does not make it YOURS.

local ctx = ...
if type(ctx) ~= "table" then return false, "NA context required" end

local names = {
    ["NA"] = true;
    ["Nameless Admin"] = true;
    ["NA Testing"] = true;
}

for _, key in ipairs({ "adminName", "mainName", "testingName" }) do
    if names[ctx[key]] ~= true then return false, "Invalid "..key end
end

if ctx.source ~= (ctx.testing and "NA testing.lua" or "Source.lua") then
    return false, "NA source mismatch"
end

return true






-- ahhhhhhh spoofy backdoor wahhhhhh 😭😭😭😭😭 i want my beloved pastebin ratttt back mr aryssoooo gayosss