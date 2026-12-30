--!strict
-- Everything that can be bought with Robux.
--
-- HOW TO OPEN THE SHOP: create each pass and product on Roblox's Creator Dashboard, then paste its
-- number into `RobloxId` below. An item whose RobloxId is 0 is hidden. With all of them at 0 there is
-- no shop button at all. docs/SHOP-GUIDE.md lists them one by one.
--
-- `Price` is what the item should cost. Players always see the real price from Roblox.
export type Item = {
	Id: string,
	-- A pass is bought once and kept forever. A product can be bought again and again.
	Kind: "Pass" | "Product",
	RobloxId: number,
	Price: number,
	Title: string,
	Words: { string },
	-- What it does. Each item uses only the ones it needs.
	Coins: number?,
	Slots: number?,
	Seconds: number?,
	CooldownSeconds: number?,
}
export type Look = {
	-- The item that unlocks it.
	Item: string,
	Title: string,
	-- One hat and one skin can be worn at the same time.
	Slot: "Hat" | "Skin",
	Model: string?,
	-- Sits on the face, so flames and crystals do not push it up.
	Face: boolean?,
	Color: { number }?,
	Rainbow: boolean?,
}

local Items: { Item } = {
	{
		Id = "StarterPack",
		Kind = "Pass",
		RobloxId = 0,
		Price = 49,
		Title = "Starter pack",
		Words = { "1,000 coins", "+ party hat" },
		Coins = 1_000,
	},
	{
		Id = "MoreSlots",
		Kind = "Pass",
		RobloxId = 0,
		Price = 199,
		Title = "+2 slots",
		Words = { "Carry 2 more", "foods. Forever!" },
		Slots = 2,
	},
	{
		Id = "DoubleCoins",
		Kind = "Pass",
		RobloxId = 0,
		Price = 249,
		Title = "2x coins",
		Words = { "Earn double.", "Forever!" },
	},
	{
		Id = "Lullaby",
		Kind = "Product",
		RobloxId = 0,
		Price = 35,
		Title = "Lullaby",
		Words = { "The giant sleeps", "for 1 minute" },
		Seconds = 60,
	},
	{
		Id = "WakeGiant",
		Kind = "Product",
		RobloxId = 0,
		Price = 75,
		Title = "Wake him!",
		Words = { "Wakes the giant", "for everyone" },
		CooldownSeconds = 300,
	},
	{ Id = "ChefHat", Kind = "Pass", RobloxId = 0, Price = 75, Title = "Chef hat", Words = {} },
	{ Id = "PropellerCap", Kind = "Pass", RobloxId = 0, Price = 100, Title = "Propeller", Words = {} },
	{ Id = "Sunglasses", Kind = "Pass", RobloxId = 0, Price = 150, Title = "Sunglasses", Words = {} },
	{ Id = "Sprinkles", Kind = "Pass", RobloxId = 0, Price = 200, Title = "Sprinkles", Words = {} },
	{ Id = "Rainbow", Kind = "Pass", RobloxId = 0, Price = 250, Title = "Rainbow", Words = {} },
}

-- What blobs can wear. Only blobs: nothing here ever touches a player's avatar.
local Looks: { [string]: Look } = {
	PartyHat = { Item = "StarterPack", Title = "Party hat", Slot = "Hat", Model = "Hat_Party" },
	ChefHat = { Item = "ChefHat", Title = "Chef hat", Slot = "Hat", Model = "Hat_Chef" },
	PropellerCap = { Item = "PropellerCap", Title = "Propeller", Slot = "Hat", Model = "Hat_Propeller" },
	Sunglasses = { Item = "Sunglasses", Title = "Sunglasses", Slot = "Hat", Model = "Hat_Sunglasses", Face = true },
	Sprinkles = { Item = "Sprinkles", Title = "Sprinkles", Slot = "Skin", Model = "Skin_Sprinkles", Color = { 255, 143, 196 } },
	Rainbow = { Item = "Rainbow", Title = "Rainbow", Slot = "Skin", Rainbow = true },
}

return {
	Items = Items,
	Looks = Looks,
	-- The two pages of the shop.
	Boosts = { "StarterPack", "MoreSlots", "DoubleCoins", "Lullaby", "WakeGiant" },
	Styles = { "PartyHat", "ChefHat", "PropellerCap", "Sunglasses", "Sprinkles", "Rainbow" },

	-- Pauses between tries when Roblox cannot say what someone owns. The last one repeats.
	OwnedRetrySeconds = { 1, 2, 5, 10, 30, 60 },
	-- While a paid product cannot be stored, keep trying for this many times and seconds.
	ReceiptTries = 10,
	ReceiptRetrySeconds = 3,
	-- Something still owed from an earlier visit waits until its owner had time to look around.
	OwedWaitSeconds = 12,
}
