--!strict
-- Original roster. income is cash per second; price is what the conveyor charges.
export type Character = { id: string, name: string, rarity: string, price: number, income: number, blurb: string }

local list: { Character } = {
	{ id = "ToastyMcGlorp", name = "Toasty McGlorp", rarity = "Common", price = 50, income = 2, blurb = "Slice of toast with frog legs" },
	{ id = "Sockodile", name = "Sockodile", rarity = "Common", price = 90, income = 3, blurb = "Crocodile that is mostly sock" },
	{ id = "BananurseKevin", name = "Bananurse Kevin", rarity = "Common", price = 160, income = 5, blurb = "Banana in a nurse hat" },
	{ id = "PigeonBriefcase", name = "Pigeon Briefcase", rarity = "Common", price = 260, income = 8, blurb = "Briefcase with pigeon head and wings" },
	{ id = "Noodlephant", name = "Noodlephant", rarity = "Rare", price = 700, income = 18, blurb = "Elephant in a ramen bowl, noodle trunk" },
	{ id = "ToiletTurtle", name = "Flushy Turtle", rarity = "Rare", price = 1200, income = 28, blurb = "Turtle whose shell is a toilet" },
	{ id = "CactoBoxer", name = "Cacto Boxer", rarity = "Rare", price = 2000, income = 45, blurb = "Cactus with boxing gloves" },
	{ id = "SirWafflesaurus", name = "Sir Wafflesaurus", rarity = "Epic", price = 6000, income = 120, blurb = "Waffle dinosaur with butter crown" },
	{ id = "MicrowaveMoose", name = "Microwave Moose", rarity = "Epic", price = 10000, income = 190, blurb = "Microwave with moose antlers and legs" },
	{ id = "DiscoShrimp", name = "Disco Shrimp", rarity = "Epic", price = 16000, income = 300, blurb = "Shrimp with disco ball head and sneakers" },
	{ id = "BlenderBull", name = "Bullissimo Blendini", rarity = "Legendary", price = 55000, income = 900, blurb = "Bull with a kitchen blender torso" },
	{ id = "PizzaPterodactyl", name = "Pizzadactyl", rarity = "Legendary", price = 95000, income = 1500, blurb = "Pterodactyl with pizza slice wings" },
	{ id = "GrandpaRocket", name = "Grandpa Rocket", rarity = "Mythic", price = 400000, income = 5500, blurb = "Bearded rocket with walking stick" },
	{ id = "OctoDJ", name = "DJ Octowubwub", rarity = "Mythic", price = 700000, income = 9500, blurb = "Octopus DJ with headphones and decks" },
	{ id = "GalaxyHamster", name = "Galaxy Hamster", rarity = "Cosmic", price = 4000000, income = 48000, blurb = "Huge cosmic hamster with planet ring" },
	{ id = "TheFinalSkibble", name = "The Final Skibble", rarity = "Cosmic", price = 9000000, income = 110000, blurb = "Many-eyed crowned jelly blob, final boss" },
}

local byId: { [string]: Character } = {}
for _, c in list do
	byId[c.id] = c
end

return { List = list, ById = byId }
