--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Characters = require(Shared:WaitForChild("Characters"))
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)
local Viewport = require(script.Parent.Viewport)
local Window = require(script.Parent.Window)

local IndexPanel = {}

function IndexPanel.create()
	local window, scroll, resize, progress
	local cards = nil

	local function buildCards()
		cards = {}
		local sorted = table.clone(Characters.List)
		table.sort(sorted, function(a, b)
			local orderA, orderB = Config.Rarities[a.rarity].order, Config.Rarities[b.rarity].order
			if orderA ~= orderB then
				return orderA < orderB
			end
			return a.price < b.price
		end)
		for order, info in sorted do
			local rarity = Config.Rarities[info.rarity]
			local frame = Theme.new("Frame", { LayoutOrder = order, Parent = scroll }, {
				Theme.corner(14),
				Theme.border(3),
			})
			local viewport = Viewport.create({
				Position = UDim2.fromOffset(6, 6),
				Size = UDim2.new(1, -12, 0, 92),
				Parent = frame,
			}, info.id, "Normal")
			local name = Theme.label({
				Position = UDim2.fromOffset(6, 98),
				Size = UDim2.new(1, -12, 0, 24),
				Parent = frame,
			})
			Theme.label({
				Text = string.upper(info.rarity),
				Font = Theme.TitleFont,
				TextColor3 = rarity.color,
				Position = UDim2.fromOffset(6, 123),
				Size = UDim2.new(1, -12, 0, 20),
				Parent = frame,
			})
			local detail = Theme.label({
				TextSize = 14,
				Stroke = 1.5,
				Position = UDim2.fromOffset(6, 144),
				Size = UDim2.new(1, -12, 0, 48),
				Parent = frame,
			})
			cards[info.id] = {
				info = info,
				frame = frame,
				viewport = viewport,
				name = name,
				detail = detail,
				color = rarity.color,
			}
		end
	end

	local function refresh()
		if not window.isOpen then
			return
		end
		if not cards then
			buildCards()
		end
		local found, total = 0, #Characters.List
		for id, card in cards do
			local has = Store.state.index[id] == true
			if has then
				found += 1
			end
			if card.found ~= has then
				card.found = has
				card.frame.BackgroundColor3 = if has then card.color:Lerp(Theme.Ink, 0.45) else Theme.Ink
				card.viewport.ImageColor3 = if has then Theme.White else Color3.new(0, 0, 0) -- silhouette
				card.viewport.BackgroundTransparency = if has then 1 else 0.8
				card.name.Text = if has then card.info.name else "???"
				card.detail.Text = if has
					then card.info.blurb
					else "$" .. Format.short(card.info.price) .. " on the belt"
			end
		end
		progress.set(found / total, string.format("%d / %d FOUND", found, total))
		resize(total)
	end

	window = Window.create("BRAINROT INDEX", Theme.Blue, refresh)
	progress = Theme.bar({ Size = UDim2.new(1, 0, 0, 34), Parent = window.body }, Theme.Green)
	scroll, resize = Window.grid(window, 46, 144, 198)
	window.relayout = refresh
	Store.onChange(function(new, old)
		-- State arrives constantly; only the index matters here.
		if Store.count(new.index) ~= Store.count(old.index) then
			refresh()
		end
	end)
	return window
end

return IndexPanel
