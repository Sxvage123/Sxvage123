--!strict
-- Short numbers for small screens: 999, 1.2K, 35K, 4.5M.
local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi" }

local Format = {}

function Format.short(value: number): string
	if value ~= value then
		return "0"
	end
	local negative = value < 0
	local amount = math.floor(math.abs(value))
	local tier = 1
	local scaled = amount :: number
	while scaled >= 1000 and tier < #SUFFIXES do
		scaled /= 1000
		tier += 1
	end
	local text
	if tier == 1 or scaled >= 100 then
		text = string.format("%d", math.floor(scaled))
	else
		-- Round down so the player is never shown more coins than they have.
		text = string.format("%.1f", math.floor(scaled * 10) / 10):gsub("%.0$", "")
	end
	return (if negative then "-" else "") .. text .. SUFFIXES[tier]
end

function Format.time(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	if total >= 3600 then
		return string.format("%dh %dm", total // 3600, total % 3600 // 60)
	elseif total >= 60 then
		return string.format("%dm %ds", total // 60, total % 60)
	end
	return string.format("%ds", total)
end

return Format
