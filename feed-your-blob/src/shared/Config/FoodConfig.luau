--!strict
-- The 16 foods. `Length` is the longest side in studs; the Blender scripts read this file so the
-- models always match. `Weight` is how often a food appears compared to others in its room.
export type Food = {
	Id: string,
	Name: string,
	Room: string,
	Growth: number,
	Heavy: boolean,
	Type: string?,
	Length: number,
	Weight: number,
	-- How the food is tipped toward the player so it reads clearly, in degrees.
	Lean: number?,
	Roll: number?,
}

local Foods: { Food } = {
	{ Id = "Crumb", Name = "Crumb", Room = "Floor", Growth = 3, Heavy = false, Length = 3, Weight = 1, Lean = 10 },
	{ Id = "Fry", Name = "French Fry", Room = "Floor", Growth = 3, Heavy = false, Length = 7, Weight = 1, Roll = 28 },
	{ Id = "Grape", Name = "Grape", Room = "Floor", Growth = 4, Heavy = false, Length = 3, Weight = 1 },
	{ Id = "MoldyCheese", Name = "Moldy Cheese", Room = "Floor", Growth = 5, Heavy = false, Type = "Toxic", Length = 5, Weight = 0.7 },

	{ Id = "Strawberry", Name = "Strawberry", Room = "Counter", Growth = 10, Heavy = false, Length = 5, Weight = 1, Roll = -14 },
	{ Id = "Cookie", Name = "Cookie", Room = "Counter", Growth = 12, Heavy = false, Length = 8, Weight = 1, Lean = 62 },
	{ Id = "Chili", Name = "Chili Pepper", Room = "Counter", Growth = 14, Heavy = false, Type = "Fire", Length = 9, Weight = 0.8, Roll = 24 },
	{ Id = "PizzaSlice", Name = "Pizza Slice", Room = "Counter", Growth = 20, Heavy = true, Length = 20, Weight = 0.8, Lean = 52 },

	{ Id = "Cupcake", Name = "Cupcake", Room = "Fridge", Growth = 40, Heavy = false, Length = 8, Weight = 1 },
	{ Id = "IceCream", Name = "Ice Cream", Room = "Fridge", Growth = 55, Heavy = false, Type = "Frost", Length = 12, Weight = 0.8, Roll = 14 },
	{ Id = "CakeSlice", Name = "Cake Slice", Room = "Fridge", Growth = 70, Heavy = true, Length = 13, Weight = 0.8 },
	{ Id = "Milk", Name = "Milk Carton", Room = "Fridge", Growth = 80, Heavy = true, Length = 18, Weight = 0.8 },

	{ Id = "Donut", Name = "Donut", Room = "Table", Growth = 150, Heavy = false, Length = 10, Weight = 1, Lean = 48 },
	{ Id = "Burger", Name = "Burger", Room = "Table", Growth = 200, Heavy = true, Length = 13, Weight = 1 },
	{ Id = "RoastChicken", Name = "Roast Chicken", Room = "Table", Growth = 300, Heavy = true, Length = 24, Weight = 0.85 },
	{ Id = "GoldenEgg", Name = "Golden Egg", Room = "Table", Growth = 400, Heavy = true, Type = "Gold", Length = 8, Weight = 0.15 },
}

local ById: { [string]: Food } = {}
for _, food in Foods do
	ById[food.Id] = food
end

return {
	List = Foods,
	ById = ById,
	RespawnMin = 8,
	RespawnMax = 15,
	-- Enough for six players filling six slots without an empty room.
	SpawnsPerRoom = { Floor = 24, Counter = 24, Fridge = 24, Table = 24 },
}
