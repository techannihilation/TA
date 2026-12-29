-- Enforce the lobby limit for direct start scripts and co-op grants too.
return function(amount, players)
    local value = tonumber(amount)
    if not value or value ~= value then value = 1000 end
    return math.max(0, math.min(100000000, value * (players or 1)))
end
