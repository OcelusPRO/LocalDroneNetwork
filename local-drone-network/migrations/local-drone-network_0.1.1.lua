-- 0.1.1 removes the "native placement preview" that moved players to the
-- local force while they held a local roboport. Undo what it left behind.
if not storage.owner_of then return end

-- Any player still on a local force goes back to its owner.
for local_name, owner_name in pairs(storage.owner_of) do
  local local_force, owner = game.forces[local_name], game.forces[owner_name]
  if local_force and owner then
    for _, player in pairs(local_force.players) do
      player.force = owner
    end
    -- Chart sharing was only enabled for that feature.
    local_force.share_chart = false
    owner.share_chart = false
  end
end

storage.swapped = nil
