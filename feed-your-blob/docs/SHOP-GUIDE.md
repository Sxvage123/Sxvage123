# Opening the Robux shop

The shop is finished but closed: there is no shop button until you do this. You have to create the
items yourself, because only the owner of a game can sell things in it. It takes about 20 minutes.

You can publish and play the game first and do this later. Nothing else depends on it.

## 1. Create 8 passes

Publish the game, then open **create.roblox.com**, choose the game, and look for **Passes** (under
Monetization). Create each one, set its price, and turn on that it is for sale.

| Pass | Price in Robux | Goes in `ShopConfig` at | Picture |
|---|---|---|---|
| Starter Pack | 49 | `StarterPack` | party hat |
| +2 Slots | 199 | `MoreSlots` | |
| 2x Coins | 249 | `DoubleCoins` | |
| Chef Hat for your blob | 75 | `ChefHat` | |
| Propeller Cap for your blob | 100 | `PropellerCap` | |
| Sunglasses for your blob | 150 | `Sunglasses` | |
| Sprinkles for your blob | 200 | `Sprinkles` | |
| Rainbow for your blob | 250 | `Rainbow` | |

Write "for your blob" in the names or descriptions, so nobody thinks their avatar gets a hat.
`art/previews/hats.png` has all the hats, to cut pictures from.

## 2. Create 2 developer products

In the same place, under **Developer Products**.

| Product | Price in Robux | Goes in `ShopConfig` at |
|---|---|---|
| Lullaby (the giant sleeps for 1 minute) | 35 | `Lullaby` |
| Wake the Giant (for everyone) | 75 | `WakeGiant` |

## 3. Paste the numbers

Every pass and product has an ID, a long number. In Studio open
**ReplicatedStorage > Shared > Config > ShopConfig** and replace the `0` behind `RobloxId` of that item.
(If you use Rojo: `src/shared/Config/ShopConfig.luau`.) Publish again.

- An item that still has `0` stays hidden, so you can start with a few of them.
- Take care not to mix them up. The game cannot know that number 123 was meant to be the chef hat.
- Players see the price from Roblox. The `Price` in the file is only shown until Roblox answers.

## 4. Try it in Studio

Purchases in Studio are only pretend and cost nothing. Saving has to work first (publish, then turn on
**Enable Studio Access to API Services**), because the shop is closed while nothing can be saved.

1. Buy the Starter Pack: 1,000 coins, and the party hat is on your blob.
2. Buy a Lullaby while the giant is awake: he falls asleep.
3. Buy Wake the Giant with someone in the kitchen: he wakes up, and the button counts down 5 minutes.
4. Stop and play again: the coins are still there, and were not given twice. Passes that you bought only
   for pretend may be gone; real ones stay.

## Good to know

- One payment never counts twice and never gets lost, also when the server crashes at that moment. If
  something cannot be used right now, for example a wake-up while a lullaby plays, it waits in the save
  and is used as soon as it makes sense.
- Do not delete a product ID from `ShopConfig` while people can still buy it. A payment for a product the
  game does not know stays open, and the Output window says so.
- There are no surprise boxes, no countdown offers and no popups, on purpose. Many players are young, and
  Roblox has extra rules for random paid items that this game does not have to deal with.
