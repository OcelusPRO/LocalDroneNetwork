-- Pure geometry helpers for the local network overlay (no game API).
local geometry = {}

--- Merges overlapping intervals of a list of {from, to}, sorted by `from`.
local function merge_intervals(intervals)
  table.sort(intervals, function(a, b) return a[1] < b[1] end)
  local merged = {}
  for _, interval in pairs(intervals) do
    local last = merged[#merged]
    if last and interval[1] <= last[2] then
      if interval[2] > last[2] then last[2] = interval[2] end
    else
      merged[#merged + 1] = { interval[1], interval[2] }
    end
  end
  return merged
end

local function same_intervals(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do
    if a[i][1] ~= b[i][1] or a[i][2] ~= b[i][2] then return false end
  end
  return true
end

--- Splits the union of axis-aligned rectangles {x1, y1, x2, y2} into
--- non-overlapping rectangles: horizontal bands between distinct y edges,
--- merged intervals per band, identical consecutive bands fused.
--- @return number[][]
function geometry.union(rects)
  local ys, seen = {}, {}
  for _, r in pairs(rects) do
    for _, y in pairs({ r[2], r[4] }) do
      if not seen[y] then seen[y] = true ys[#ys + 1] = y end
    end
  end
  table.sort(ys)

  -- Sweep top to bottom, keeping only the rectangles spanning the current
  -- band, so large networks (whole-surface map overlay) stay cheap.
  local by_top = {}
  for i, r in pairs(rects) do by_top[i] = r end
  table.sort(by_top, function(a, b) return a[2] < b[2] end)
  local next_rect, active = 1, {}

  local result = {}
  local previous, band_start = nil, nil
  for i = 1, #ys - 1 do
    local top = ys[i]
    while by_top[next_rect] and by_top[next_rect][2] <= top do
      active[#active + 1] = by_top[next_rect]
      next_rect = next_rect + 1
    end
    local still, intervals = {}, {}
    for _, r in pairs(active) do
      if r[4] > top then
        still[#still + 1] = r
        intervals[#intervals + 1] = { r[1], r[3] }
      end
    end
    active = still
    intervals = merge_intervals(intervals)
    if previous and same_intervals(previous, intervals) then
      -- extend the current band
    else
      if previous then
        for _, iv in pairs(previous) do result[#result + 1] = { iv[1], band_start, iv[2], top } end
      end
      previous, band_start = intervals, top
    end
  end
  if previous then
    for _, iv in pairs(previous) do result[#result + 1] = { iv[1], band_start, iv[2], ys[#ys] } end
  end
  return result
end

--- Links between connected roboports (areas touching), reduced to a minimum
--- spanning tree so dense networks stay readable.
--- @param nodes {x: number, y: number, r: number}[]
--- @return {[1]: integer, [2]: integer}[] pairs of node indices
function geometry.spanning_links(nodes)
  local n = #nodes
  local in_tree, best, parent = {}, {}, {}
  local links = {}
  for i = 1, n do best[i] = math.huge end
  for root = 1, n do
    if not in_tree[root] then
      best[root] = 0
      while true do
        local current, current_cost = nil, math.huge
        for i = 1, n do
          if not in_tree[i] and best[i] < current_cost then current, current_cost = i, best[i] end
        end
        if not current then break end
        in_tree[current] = true
        if parent[current] then links[#links + 1] = { parent[current], current } end
        local a = nodes[current]
        for i = 1, n do
          if not in_tree[i] then
            local b = nodes[i]
            local dx, dy = math.abs(a.x - b.x), math.abs(a.y - b.y)
            if math.max(dx, dy) <= a.r + b.r then
              local cost = dx * dx + dy * dy
              if cost < best[i] then best[i], parent[i] = cost, current end
            end
          end
        end
      end
    end
  end
  return links
end

return geometry
