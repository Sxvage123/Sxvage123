# 02: Numbers and game math
Put every number from DESIGN into `Config` modules, then write the pure logic with no Roblox calls: growth to size, income, forms, trophies, carry slots, noise, upgrade costs, offline earnings, what unlocks when.
- Validate the config itself: costs rise, thresholds rise, every food has a room and a model name.
- Simulate 200+ players of low, average and high skill.
**Done when:** the first bite reaches size 2, the second slot is affordable around 2 minutes, average first breakout is 45-70 minutes, and edge cases are tested (exact thresholds, ties between food types, zero food, clock going backwards).
