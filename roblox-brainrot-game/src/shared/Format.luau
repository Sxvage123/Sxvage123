--!strict
-- Number and time formatting shared by server and client.
local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- Rounds down, so a player never sees more cash than they have. 1254321 -> "1.25M"
function Format.short(n: number): string
	if n ~= n then
		return "0"
	end
	local sign = if n < 0 then "-" else ""
	n = math.abs(n)
	if n == math.huge then
		return sign .. "inf"
	end
	if n < 1000 then
		local tenths = math.floor(n * 10 + 1e-6) / 10
		if tenths == 0 then
			return "0"
		elseif tenths % 1 == 0 then
			return sign .. string.format("%d", tenths)
		end
		return sign .. string.format("%.1f", tenths)
	end

	local tier = 1
	while n >= 1000 and tier < #SUFFIXES do
		n /= 1000
		tier += 1
	end
	if n >= 1000 then
		return sign .. string.format("%.2e", n * 1000 ^ (tier - 1))
	end
	local decimals = if n >= 100 then 0 elseif n >= 10 then 1 else 2
	local power = 10 ^ decimals
	local text = string.format("%." .. decimals .. "f", math.floor(n * power + 1e-6) / power)
	if decimals > 0 then
		text = (text:gsub("0+$", ""))
		text = (text:gsub("%.$", ""))
	end
	return sign .. text .. SUFFIXES[tier]
end

-- 65 -> "1:05", 3725 -> "1:02:05". Rounds up so a countdown only shows 0:00 when finished.
function Format.time(seconds: number): string
	if seconds ~= seconds or seconds == math.huge then
		return "--:--"
	end
	local total = math.max(0, math.ceil(seconds - 1e-6))
	local h = total // 3600
	local m = (total % 3600) // 60
	local s = total % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

return Format
