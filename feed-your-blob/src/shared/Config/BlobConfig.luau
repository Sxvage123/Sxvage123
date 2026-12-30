--!strict
-- Blob sizes and forms.
return {
	Sizes = {
		-- `Scale` is the blob's height in studs. A player is about 5 studs tall.
		{ Growth = 0, Income = 1, Scale = 3 },
		{ Growth = 3, Income = 2, Scale = 4 },
		{ Growth = 15, Income = 4, Scale = 5.5 },
		{ Growth = 50, Income = 8, Scale = 7.5 },
		{ Growth = 150, Income = 15, Scale = 10 },
		{ Growth = 400, Income = 30, Scale = 13 },
		{ Growth = 1_000, Income = 60, Scale = 16.5 },
		{ Growth = 2_500, Income = 120, Scale = 20.5 },
		{ Growth = 6_000, Income = 250, Scale = 25 },
		{ Growth = 15_000, Income = 500, Scale = 30 },
	},

	-- The form is re-chosen at each size-up in this range.
	FormFromSize = 5,

	-- Order breaks ties: the later, rarer form wins. `Color` tints the body; `AddOn` is the extra model.
	-- `HatUp` is how much higher a hat sits on a 10 stud blob, on top of the flames or crystals.
	Forms = {
		{ Id = "Plain", Name = "Plain Blob", IncomeMultiplier = 1, Color = { 126, 217, 87 } },
		{ Id = "Toxic", Name = "Toxic Blob", IncomeMultiplier = 1.1, Color = { 157, 78, 221 }, AddOn = "ToxicGoo", HatUp = 0.5 },
		{ Id = "Fire", Name = "Fire Blob", IncomeMultiplier = 1.25, Color = { 255, 107, 53 }, AddOn = "FireHair", HatUp = 3.1 },
		{ Id = "Frost", Name = "Frost Blob", IncomeMultiplier = 1.5, Color = { 116, 211, 255 }, AddOn = "FrostCrystals", HatUp = 2.7 },
		{ Id = "Gold", Name = "Gold Blob", IncomeMultiplier = 2, Color = { 255, 201, 60 }, AddOn = "GoldCrown", HatUp = 2.2 },
	},
}
