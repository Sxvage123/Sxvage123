# ROT RUSH: shared contract

Original brainrot tycoon. Silly characters ride a conveyor; players buy them, they walk to the
buyer's base and earn cash; players steal from unlocked bases, slap thieves, rebirth and
collect the index. Do not copy names, characters, maps or code from existing games. No real-money purchases.

Everything is Luau, `--!strict` where practical. Files map to Roblox as follows:
- src/shared/X.luau  -> ReplicatedStorage.Shared.X (ModuleScript)
- src/server/X.luau  -> ServerScriptService.Server.X (ModuleScript); Main.server.luau -> Script "Main"
- src/client/X.luau  -> StarterPlayer.StarterPlayerScripts.Client.X (ModuleScript); Main.client.luau -> LocalScript "Main"
"Server" and "Client" are Folders. Siblings are required with `require(script.Parent.X)`,
shared with `require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("X"))`.
Config.luau and Characters.luau are fixed; ask the lead to change them.
No external asset ids that you have not verified: no invented rbxassetid numbers. Use Parts, Gui, built-in
rbxasset:// sounds/textures shipped with the engine, ParticleEmitter defaults.

## Shared modules
- Format.luau: `Format.short(n) -> "1.25M"`, `Format.time(seconds) -> "1:05"`
- CharacterBuilder.luau: `CharacterBuilder.build(id, mutation: string?) -> Model`
  - Uses ReplicatedStorage.BrainrotModels:FindFirstChild(id) if present (imported Blender Model/MeshPart; clone
    and normalise it), else builds from Parts. Must be recognisable from its blurb, 15-45 parts (Glitched may add up to 6 more).
  - Model.Name=id, PrimaryPart "Root" (invisible, centre-bottom feet at Root.Position.Y - Root.Size.Y/2),
    faces -Z, about 5 studs tall (Cosmic 8). Root is Anchored; other parts are unanchored, Massless,
    CanCollide=false, welded to Root with WeldConstraint. Move it with PivotTo on the anchored Root.
  - Attributes: CharacterId, Mutation. Mutation recolours/adds particles.
- Income: `income * mutation.multiplier * (1 + rebirths*RebirthIncomeBonus) * event.income`

## World (src/server/MapBuilder.luau), `MapBuilder.build() -> MapInfo` (idempotent)
Creates Workspace.Map, sets Lighting. No other module creates static geometry.
```
type Plot = { index:number, model:Model, spawn:CFrame,      -- where the owner spawns, facing the belt
  slots:{CFrame},        -- Config.MaxSlots pedestal TOP surfaces, facing the plot entrance
  slotParts:{BasePart},  -- pedestal parts, same order
  collectPart:BasePart,  -- touch to collect cash
  lockPart:BasePart,     -- touch to raise the shield
  shield:BasePart,       -- wall across the ONLY entrance; starts Transparency=1, CanCollide=false
  zone:BasePart,         -- invisible non-colliding volume covering the base interior
  sign:TextLabel, cashLabel:TextLabel, lockLabel:TextLabel }
type MapInfo = { plots:{Plot}, conveyorStart:CFrame, conveyorEnd:CFrame, -- belt top surface
  conveyorPart:BasePart, lobbySpawn:CFrame }
```
Config.MaxPlayers plots, 4 per side of a straight belt. Plots are walled so the shield really blocks entry.

## Remotes: ReplicatedStorage.Remotes (Folder), created by server Main before anything else
RemoteEvents, server -> client:
- `State` (state): `{cash, pending, rebirths, slots, rebirthCost, inventory={ [slotIndex as string]={id,mutation} },
  index={ [id]=true }, lockedUntil:number, lockReadyAt:number, carrying:string?, plotIndex:number }`
  (times are workspace:GetServerTimeNow())
- `Notify` (text:string, kind:"info"|"good"|"bad"|"epic")
- `Event` (eventId:string|nil, endsAt:number)
- `Fx` (name:string, position:Vector3, data:any?) names: "buy","collect","steal","slap","rebirth","jackpot"
RemoteEvents, client -> server: `Slap` (), `Sell` (slotIndex:number), `Rebirth` (), `Collect` ()
The client is never trusted: validate types, rate limit, check ownership and distance on the server.
ProximityPrompts, created by the server on character Roots: ObjectText=name, ActionText "Buy $90" / "Steal" / "Sell $45".
Workspace attributes: EventId, EventEndsAt. Player attributes: PlotIndex, Carrying, Stunned.
Character instances live in Workspace.Brainrots; each has attributes CharacterId, Mutation, State
("Belt"|"Walking"|"Placed"|"Carried"), OwnerUserId (0 if none), SlotIndex, and a BillboardGui made by the SERVER.

## Rules
- Buying reserves a free slot (else notify), charges, and the character walks to the slot. No double-spend or dupes.
- Steal: hold prompt on another player's Placed character while their shield is down and the thief has a free slot.
  Thief carries it at CarrySpeed; reaching their own zone transfers it. Slap, death or leaving returns it to the owner.
  If the owner leaves mid-steal, the theft is cancelled and the owner's save still has it. Never save an item in two inventories.
- Rebirth needs cash >= cost: wipes cash and inventory, keeps index, +1 rebirth.
- Data: UpdateAsync with session locking, retry, autosave, BindToClose; must work (unsaved) when Studio API access is off.
  Never overwrite a save after a failed load.
